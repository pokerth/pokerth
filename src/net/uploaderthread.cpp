/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2012 Felix Hammer, Florian Thauer, Lothar May          *
 *                                                                           *
 * This program is free software: you can redistribute it and/or modify      *
 * it under the terms of the GNU Affero General Public License as            *
 * published by the Free Software Foundation, either version 3 of the        *
 * License, or (at your option) any later version.                           *
 *                                                                           *
 * This program is distributed in the hope that it will be useful,           *
 * but WITHOUT ANY WARRANTY; without even the implied warranty of            *
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the             *
 * GNU Affero General Public License for more details.                       *
 *                                                                           *
 * You should have received a copy of the GNU Affero General Public License  *
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.     *
 *                                                                           *
 *                                                                           *
 * Additional permission under GNU AGPL version 3 section 7                  *
 *                                                                           *
 * If you modify this program, or any covered work, by linking or            *
 * combining it with the OpenSSL project's OpenSSL library (or a             *
 * modified version of that library), containing parts covered by the        *
 * terms of the OpenSSL or SSLeay licenses, the authors of PokerTH           *
 * (Felix Hammer, Florian Thauer, Lothar May) grant you additional           *
 * permission to convey the resulting work.                                  *
 * Corresponding Source for a non-source form of such a combination          *
 * shall include the source code for the parts of OpenSSL used as well       *
 * as that of the covered work.                                              *
 *****************************************************************************/

#include <net/uploaderthread.h>
#include <net/uploadhelper.h>
#include <net/uploadcallback.h>
#include <net/netexception.h>
#include <boost/filesystem.hpp>
#include <core/loghelper.h>

#include <algorithm>
#include <cstdio>
#include <fstream>

#define UPLOAD_DELAY_MSEC					100
// Pause after a failed upload in retry mode: doubled with every failure.
#define UPLOADER_RETRY_MIN_SEC				60
#define UPLOADER_RETRY_MAX_SEC				1800
// An upload which has not moved for this long counts as failed.
#define UPLOADER_TRANSFER_TIMEOUT_MSEC		60000

using namespace std;
using namespace boost::filesystem;


UploaderThread::UploaderThread(UploadCallback *callback)
	: m_uploadInProgress(false), m_callback(callback), m_retry(false), m_retryDelaySec(0)
{
	m_uploadHelper.reset(new UploadHelper());
}

UploaderThread::~UploaderThread()
{
}

void
UploaderThread::QueueUpload(const string &url, const string &user, const string &pwd, const string &filename, size_t filesize, const string &httpPost)
{
	boost::mutex::scoped_lock lock(m_uploadQueueMutex);
	m_uploadQueue.push_back(UploadData(url, user, pwd, filename, filesize, httpPost));
	WriteJournal();
}

void
UploaderThread::EnableRetry(const string &journalFile)
{
	m_retry = true;
	m_journalFile = journalFile;
	m_uploadHelper->SetTransferTimeout(UPLOADER_TRANSFER_TIMEOUT_MSEC);
}

list<string>
UploaderThread::ReadJournal(const string &journalFile)
{
	list<string> names;
	ifstream in(journalFile.c_str());
	string line;
	while (getline(in, line)) {
		if (!line.empty() && line[line.size() - 1] == '\r')
			line.erase(line.size() - 1);
		if (!line.empty())
			names.push_back(line);
	}
	return names;
}

void
UploaderThread::WriteJournal() const
{
	if (!m_retry || m_journalFile.empty())
		return;
	boost::system::error_code ec;
	if (m_uploadQueue.empty()) {
		remove(path(m_journalFile), ec);
		return;
	}
	// Written to a temporary file and renamed, so that a crash leaves either
	// the old or the new list, never half of one.
	const string tmpFile(m_journalFile + ".tmp");
	{
		ofstream out(tmpFile.c_str(), ios_base::out | ios_base::trunc);
		for (UploadDataQueue::const_iterator i = m_uploadQueue.begin(); i != m_uploadQueue.end(); ++i)
			out << path(i->filename).filename().string() << "\n";
		if (!out) {
			LOG_ERROR("Avatar upload list " << m_journalFile << " could not be written.");
			return;
		}
	}
	rename(path(tmpFile), path(m_journalFile), ec);
	if (ec)
		LOG_ERROR("Avatar upload list " << m_journalFile << " could not be written: " << ec.message());
}

void
UploaderThread::UploadSucceeded(const string &filename)
{
	size_t pending;
	{
		boost::mutex::scoped_lock lock(m_uploadQueueMutex);
		if (!m_uploadQueue.empty())
			m_uploadQueue.pop_front();
		WriteJournal();
		pending = m_uploadQueue.size();
	}
	if (m_retryDelaySec) {
		LOG_MSG("Avatar upload works again, " << pending << " still pending.");
		m_retryDelaySec = 0;
	}
	LOG_MSG("Avatar uploaded: " << path(filename).filename().string());
}

void
UploaderThread::UploadFailed(const string &filename, const string &reason)
{
	size_t pending;
	{
		boost::mutex::scoped_lock lock(m_uploadQueueMutex);
		pending = m_uploadQueue.size();
	}
	m_retryDelaySec = m_retryDelaySec ? min<unsigned>(m_retryDelaySec * 2, UPLOADER_RETRY_MAX_SEC) : UPLOADER_RETRY_MIN_SEC;
	m_nextAttempt = chrono::steady_clock::now() + chrono::seconds(m_retryDelaySec);
	LOG_ERROR("Avatar upload of " << path(filename).filename().string() << " failed: " << reason
			  << " - " << pending << " pending, next attempt in " << m_retryDelaySec << "s.");
}

void
UploaderThread::Main()
{
	string lastfile;
	while (!ShouldTerminate()) {
		try {
			if (m_uploadInProgress) {
				m_uploadInProgress = !m_uploadHelper->Process();
				if (!m_uploadInProgress && m_retry)
					UploadSucceeded(lastfile);
			}

			if (!m_uploadInProgress) {
				string lastMsg(m_uploadHelper->ResetLastMessage());
				if (!lastMsg.empty() && m_callback) {
					m_callback->UploadCompleted(lastfile, lastMsg);
				}
				Msleep(UPLOAD_DELAY_MSEC);
				if (m_retry && m_retryDelaySec && chrono::steady_clock::now() < m_nextAttempt)
					continue;
				UploadData data;
				{
					boost::mutex::scoped_lock lock(m_uploadQueueMutex);
					if (!m_uploadQueue.empty()) {
						data = m_uploadQueue.front();
						lastfile = data.filename;
						// In retry mode the entry stays queued until it has
						// arrived, see UploadSucceeded().
						if (!m_retry)
							m_uploadQueue.pop_front();
						else {
							boost::system::error_code ec;
							if (data.filename.empty() || data.filesize == 0 || !exists(path(data.filename), ec)) {
								// Nothing left to send - drop it, or it would
								// block the queue forever.
								m_uploadQueue.pop_front();
								WriteJournal();
								if (!data.filename.empty())
									LOG_ERROR("Avatar upload of " << path(data.filename).filename().string()
											  << " skipped: the file is gone.");
								continue;
							}
						}
					}
				}
				if (!data.filename.empty() && data.filesize > 0) {
					path filepath(data.filename);
					string url(data.address);
					if (data.httpPost.empty()) {
						url += filepath.filename().string();
					}
					m_uploadHelper->Init(url, filepath.string(), data.user, data.pwd, data.filesize, data.httpPost);
					m_uploadInProgress = true;
				}
			}
		} catch (const NetException &e) {
			m_uploadInProgress = false;
			if (m_retry) {
				const string detail(m_uploadHelper->GetLastErrorText());
				UploadFailed(lastfile, detail.empty() ? string(e.what()) : detail);
			} else {
				LOG_ERROR("Upload failed: " << e.what());
				if (m_callback) {
					m_callback->UploadError(lastfile, e.what());
				}
			}
		}
	}
}
