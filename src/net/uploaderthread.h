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
/* Network file upload thread. */

#ifndef _UPLOADERTHREAD_H_
#define _UPLOADERTHREAD_H_

#include <boost/shared_ptr.hpp>
#include <chrono>
#include <deque>
#include <list>
#include <string>
#include <core/thread.h>


#define UPLOADER_THREAD_TERMINATE_TIMEOUT		THREAD_WAIT_INFINITE
class UploadHelper;
class UploadCallback;

class UploaderThread : public Thread
{
public:

	UploaderThread(UploadCallback *callback = NULL);
	virtual ~UploaderThread();

	void QueueUpload(const std::string &url, const std::string &user, const std::string &pwd, const std::string &filename, size_t filesize, const std::string &httpPost = "");

	// Server avatar uploads, call before Run().
	//
	// With retry, a failed upload stays at the head of the queue and is tried
	// again after a pause which grows up to UPLOADER_RETRY_MAX_SEC, so that an
	// unreachable web server holds the queue instead of losing it. The queue
	// is mirrored into journalFile (one file name per line, without the
	// directory), so that it survives a restart; see ReadJournal().
	void EnableRetry(const std::string &journalFile);

	// File names a previous run left in the journal.
	static std::list<std::string> ReadJournal(const std::string &journalFile);

protected:
	struct UploadData {
		UploadData() : filesize(0) {}
		UploadData(const std::string &a, const std::string &u, const std::string &p, const std::string &f, size_t s, const std::string &h)
			: address(a), user(u), pwd(p), filename(f), filesize(s), httpPost(h) {}

		std::string address;
		std::string user;
		std::string pwd;
		std::string filename;
		size_t filesize;
		std::string httpPost;
	};

	typedef std::deque<UploadData> UploadDataQueue;

	// Main function of the thread.
	virtual void Main();

	// Retry mode only; the queue mutex must be held.
	void WriteJournal() const;
	void UploadSucceeded(const std::string &filename);
	void UploadFailed(const std::string &filename, const std::string &reason);

private:

	UploadDataQueue m_uploadQueue;
	mutable boost::mutex m_uploadQueueMutex;

	boost::shared_ptr<UploadHelper> m_uploadHelper;
	bool m_uploadInProgress;
	UploadCallback *m_callback;

	bool m_retry;
	std::string m_journalFile;
	unsigned m_retryDelaySec;
	std::chrono::steady_clock::time_point m_nextAttempt;
};

#endif

