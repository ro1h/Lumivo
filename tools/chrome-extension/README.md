# Play in Lumivo

The extension sends the direct HTTP or HTTPS address of the HTML5 video currently playing to Lumivo, and it can also open tabs that point at a direct media address. Web sign-ins, DRM, blob addresses and browser-only video streams have to be played in the browser.

1. Open the extensions page in Chrome or Edge and turn on Developer mode.
2. Choose "Load unpacked" and select this directory.
3. Open the media address, click the extension button, then click "Open address in Lumivo".

While Lumivo is running, the extension sends the address through `127.0.0.1:18765`. To start Lumivo when it is closed, first run `install-protocol.cmd` in this directory to register `lumivo://play`. Inside the player you can also paste an HTTP, HTTPS or RTSP media link directly through "Open media URL".
