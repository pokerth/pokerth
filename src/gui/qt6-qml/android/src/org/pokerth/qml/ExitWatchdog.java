/*****************************************************************************
 * PokerTH - The open source texas holdem engine                             *
 * Copyright (C) 2006-2026 Felix Hammer, Florian Thauer, Lothar May          *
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
 *****************************************************************************/

package org.pokerth.qml;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

/**
 * Ends the process if Qt's activity teardown hangs.
 *
 * QtActivityBase.onDestroy() (Qt 6.9-6.11) calls the native terminateQt() on
 * the Android UI thread. When the app was in the background, that calls
 * QCoreApplication::quit(), which delivers the termination SYNCHRONOUSLY to
 * the Qt thread (QPlatformIntegration::quit → SynchronousDelivery →
 * flushWindowSystemEvents waits on a QWaitCondition), and afterwards waits
 * until main() has returned. If the Qt thread does not get there - it is
 * busy, blocked, or the quit is refused - the UI thread waits and Android
 * reports an ANR (Play Console, 2.1.12: QtActivityBase.onDestroy →
 * flushWindowSystemEvents → pthread_cond_wait). In that report the Qt thread
 * was running QML JavaScript (QV4 GC): Qt freezes its event loop while the
 * app is in the background, but the network thread keeps queueing lobby and
 * game updates to it; on resume (startAll() in terminateQt) the whole backlog
 * is delivered BEFORE the termination event.
 *
 * The activity is being destroyed for good at that point and Qt ends the
 * process with System.exit(0) right after terminateQt() anyway, so a hang
 * only delays the inevitable. Activity.onDestroy() - which QtActivityBase
 * calls first - dispatches onActivityDestroyed(); from there a daemon thread
 * kills the process if it is still alive after the grace period. A process
 * that ends itself counts neither as a crash nor as an ANR.
 */
public class ExitWatchdog {
    private static final String TAG = "PokerTH";

    // Long enough for the regular shutdown (the network client join in
    // Session::terminateNetworkClient() alone may take up to 2 s), short
    // enough to stay below Android's 5 s ANR limit.
    private static final long GRACE_MS = 3500;

    private static boolean s_installed = false;

    public static synchronized void install(Context context) {
        if (s_installed || context == null)
            return;
        Context appContext = context.getApplicationContext();
        if (!(appContext instanceof Application))
            return;
        ((Application) appContext).registerActivityLifecycleCallbacks(new Callbacks());
        s_installed = true;
    }

    private static final class Callbacks implements Application.ActivityLifecycleCallbacks {
        @Override
        public void onActivityDestroyed(Activity activity) {
            // A recreation for a configuration change keeps Qt running
            // (QtActivityBase skips terminateQt() then) - nothing to guard.
            if (activity.isChangingConfigurations())
                return;
            Thread watchdog = new Thread(() -> {
                try {
                    Thread.sleep(GRACE_MS);
                } catch (InterruptedException e) {
                    return;
                }
                Log.w(TAG, "Qt shutdown did not finish within " + GRACE_MS
                        + " ms after onDestroy - ending the process");
                Process.killProcess(Process.myPid());
            }, "PokerTH-ExitWatchdog");
            watchdog.setDaemon(true);
            watchdog.start();
        }

        @Override public void onActivityCreated(Activity activity, Bundle savedInstanceState) {}
        @Override public void onActivityStarted(Activity activity) {}
        @Override public void onActivityResumed(Activity activity) {}
        @Override public void onActivityPaused(Activity activity) {}
        @Override public void onActivityStopped(Activity activity) {}
        @Override public void onActivitySaveInstanceState(Activity activity, Bundle outState) {}
    }
}
