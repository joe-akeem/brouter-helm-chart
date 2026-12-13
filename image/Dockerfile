# BRouter image built from the upstream sources of a release tag.
#
# Upstream (abrensch/brouter) has not published release images since v1.7.8. This file follows the
# upstream Dockerfile on `master` (non-root user, Temurin JRE) but fetches the sources of a release
# tag, so the image matches a released BRouter version. Switch back to ghcr.io/abrensch/brouter as
# soon as upstream publishes release images again.

# The jar is architecture independent: build once on the build host, only the runtime stage runs
# per target platform.
FROM --platform=$BUILDPLATFORM eclipse-temurin:17.0.21.1_2-jdk-noble AS build

ARG BROUTER_VERSION=v1.7.10
# Commit of the tag above. The build fails if the tag was moved.
ARG BROUTER_COMMIT=4d2639af77ea5ed9c30d3e400764eb6f9e8522da

RUN apt-get update \
    && apt-get install -y --no-install-recommends git \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /brouter
RUN git clone --quiet --depth 1 --branch "$BROUTER_VERSION" https://github.com/abrensch/brouter.git . \
    && test "$(git rev-parse HEAD)" = "$BROUTER_COMMIT" \
    && sed -i 's/\r$//' gradlew && chmod +x gradlew

# Upstream CI runs the tests for every tag; only build the server jar here.
RUN --mount=type=cache,target=/root/.gradle ./gradlew --no-daemon :brouter-server:fatJar

FROM eclipse-temurin:17.0.21.1_2-jre-noble

ARG BROUTER_VERSION=v1.7.10
LABEL org.opencontainers.image.title="brouter" \
      org.opencontainers.image.description="BRouter routing server built from the upstream sources" \
      org.opencontainers.image.version="$BROUTER_VERSION" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.source="https://github.com/joe-akeem/brouter-helm-chart"

# The noble base image ships a user "ubuntu" with uid/gid 1000; BRouter uses that id like upstream.
RUN userdel --remove ubuntu 2>/dev/null || true \
    && groupadd --gid 1000 brouter \
    && useradd --uid 1000 --gid brouter --home-dir /app --no-create-home brouter \
    && mkdir -p /app /segments4 /customprofiles \
    && chown brouter:brouter /app /segments4 /customprofiles

WORKDIR /app
COPY --from=build /brouter/brouter-server/build/libs/brouter-*-all.jar /app/brouter.jar
COPY --from=build /brouter/misc/profiles2/ /profiles2/
COPY --chmod=755 server.sh /app/server.sh

ENV CLASSPATH=/app/brouter.jar \
    SEGMENTSPATH=/segments4 \
    PROFILESPATH=/profiles2 \
    CUSTOMPROFILESPATH=/customprofiles

USER 1000:1000

EXPOSE 17777

CMD ["/app/server.sh"]
