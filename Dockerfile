# HADAL race host. The game itself is built with Flutter, not with this file.
# Release with tools/release_host.sh, then press Redeploy in AletCloud.
FROM dart:stable AS build
WORKDIR /app
COPY server/cloud/packages.yaml ./pubspec.yaml
RUN dart pub get
COPY lib/core/new_uuid.dart lib/core/
COPY lib/features/descent/sim lib/features/descent/sim
COPY lib/features/multiplayer/data/race_timing.dart lib/features/multiplayer/data/
COPY lib/features/multiplayer/domain/pilot_name.dart lib/features/multiplayer/domain/quick_message.dart lib/features/multiplayer/domain/ranked_rules.dart lib/features/multiplayer/domain/
COPY server server
RUN dart compile exe server/cloud/main.dart -o /app/host

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/host /host
USER 65532
CMD ["/host"]
