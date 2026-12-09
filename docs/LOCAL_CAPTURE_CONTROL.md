# Local recording and screenshot control

Turn it on under **Settings → Playback → Allow Local Control of Recording and Screenshots**, then click **Copy Connection Info**. Enter the address and the `Authorization: Bearer …` header in your local tool. The feature is off at every launch, and each time it is turned on a new credential is generated. Turning the feature off invalidates the credential immediately and leaves any recording in progress running, so it can be stopped manually in the app.

The default address is `http://127.0.0.1:18765/control/`. Use a native local HTTP client and send the copied `Authorization` header with every request. Write operations use an empty request body, or you can send `{}` with `Content-Type: application/json`.

| Method | Path | Action |
|---|---|---|
| `GET` | `/control/state` | Query recording, screenshot and instant replay state |
| `POST` | `/control/screenshot` | Save the current frame using the existing screenshot settings |
| `POST` | `/control/record/start` | Start recording using the existing recording settings |
| `POST` | `/control/record/stop` | Stop recording and let the recorder finalize |
| `POST` | `/control/replay/save` | Write out the existing instant replay buffer; instant replay must first be turned on in the app |

`202 accepted` means the app accepted the action; the file is still written asynchronously by the recorder or the screenshot handler. Starting or stopping again returns `200 unchanged`. The state endpoint returns `recording`, `recordingFailed`, `replayEnabled`, `replaySaving`, `screenshotBusy` and `screenshotSaved`, all booleans. `409` means the app is busy or the operation is unavailable. `429` means requests are too frequent: read requests must be at least 250 ms apart and write requests at least 300 ms apart.

The interface follows the local recording control entry point proposed by Arucious.
