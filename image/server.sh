#!/bin/sh
# BRouter standalone server.
#
# Taken from upstream misc/scripts/standalone/server.sh on `master` (commit 9342619, MIT,
# (c) BRouter contributors): unlike the script in the v1.7.10 tag it reads PORT, MAXTHREADS and
# JAVA_OPTS from the environment. Drop this file once upstream ships it in a release.
#
# java -cp brouter.jar btools.server.RouteServer <segmentdir> <profiledir> <customprofiledir> <port> <maxthreads> [bindaddress]

cd "$(dirname "$0")" || exit 1

# maxRunningTime is the request timeout in seconds, set to 0 to disable timeout
PORT=${PORT:-17777}
MAXTHREADS=${MAXTHREADS:-1}
JAVA_OPTS=${JAVA_OPTS:-"-Xmx128M -Xms128M -Xmn8M -DmaxRunningTime=300 -DuseRFCMimeType=false"}

CLASSPATH=${CLASSPATH:-"../brouter.jar"}
SEGMENTSPATH=${SEGMENTSPATH:-"../segments4"}
PROFILESPATH=${PROFILESPATH:-"../profiles2"}
CUSTOMPROFILESPATH=${CUSTOMPROFILESPATH:-"../customprofiles"}

# JAVA_OPTS and BINDADDRESS are split into words on purpose.
# shellcheck disable=SC2086
exec java $JAVA_OPTS -cp "$CLASSPATH" btools.server.RouteServer "$SEGMENTSPATH" "$PROFILESPATH" "$CUSTOMPROFILESPATH" "$PORT" "$MAXTHREADS" $BINDADDRESS
