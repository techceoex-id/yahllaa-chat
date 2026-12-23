# Video in the quality report (`UTDQualityVideoSample`)

`UTDQualityReporter` now adds a `video` object to the `POST /api/v1/quality` report when there is video. A report without video is the report it always was (no `video` key).

| key | meaning |
|---|---|
| `direction` | `send` (this phone publishes: the figures are what it SENDS) or `receive` (the figures are what it gets). A phone that does both reports what it sends. An older kit does not say: the engine stores null. |
| `bitrate`, `fps`, `packet_loss` (0..1), `width`, `height` | over the window since the last report |
| `frozen_frames` | frames dropped by the decoder since the last report (`receive`) |
| `quality_limit` | the encoder's own reason: `none`, `bandwidth`, `cpu`, `other` (`send`) |
| `source_fps` | what the camera produces, against `fps` (what is sent) |
| `freeze_count`, `total_freeze_ms` | freezes since the last report and their length (`receive`) |

Every figure is nullable: null is "not measured", never a zero. `source_fps`, `freeze_count` and `total_freeze_ms` need a media client that reports them (the current `utd_media_client` does not yet): until then they are absent from the report. The engine reads `source_fps` and `direction` today; it ignores `freeze_count` and `total_freeze_ms`.

The first tick after a video track appears (or is published again) is a baseline and carries no video.

`UTDQualityApi.report` keeps its signature: the video object travels in `extraTop`, so an app that overrides `report` keeps compiling.
