# Controller Panel

The "Controller mapping" button for capture cards, PS5 streaming and Xbox streaming all open the right-hand panel. The controller icon in the Pro mode toolbar, the fullscreen control bar and the minimal capsule also opens the panel. When keyboard and mouse have been released, you can use Ctrl+Alt+F1.

## First-time setup

1. Under "Connection", choose PS5 or Xbox, pair or sign in, then select the console. When viewing through a capture card, choose "Stream controller only".
2. Under "Method", choose a physical controller or keyboard and mouse. With a physical controller, the Bindings and Feel pages are disabled. For a physical controller, you can customise in "Method" which console button each physical button maps to: third-party controllers without a touchpad can map an "extra button" or a paddle to touchpad press, and other buttons can be changed too. The default matches the previous standard controller layout, and extra buttons and paddles are not forwarded by default. This mapping is saved in preferences and shared by PS5, Xbox and Moonlight. When a PS5 physical controller has a gyroscope, you can also enable "Gyro aiming (mapped to right stick)" in "Method", with triggering by holding L2 or L2/R2 and stationary / L2 auto-calibration.
3. Under "Bindings", choose On foot or Driving. Below each controller button is its keyboard/mouse mapping in the current layout; hover to see the full primary and alternate keys. Click a button, the centre of a stick, or the direction arrows around it to record the primary key; alternate keys are on the edit card below the diagram. L3 + R3 and Xbox's LS + RS are at the top right of the diagram; touchpad gestures, slow walk, menu stick and half throttle are in "List". Esc cancels and Backspace clears. On a conflict you can choose to move the existing binding. Click "Try it" to view input locally.
4. Under "Feel", confirm the mouse DPI, then adjust sensitivity, horizontal/vertical linking, smoothing, inversion and mouse control of the right stick. Aiming, driving, curves and calibration can be expanded as needed.
5. Click "Start keyboard and mouse control". By default F1 releases, F2 opens the quick reference, and F6 switches between On foot and Driving. The actual keys follow the current profile. "Edit" in the quick reference opens the current layout.

When the window is wide enough, the video gives up the space on the right. In a narrow window the panel can be collapsed to a vertical strip. Drag the left edge to resize the panel between 380 and 520 logical pixels. While the mouse is controlling the game, press the release key shown on the panel to resume editing.

## Push both sticks inward and dead zone testing

- In the On foot and Driving layouts, holding T by default pushes the left stick fully right and the right stick fully left. Releasing it restores normal input. Change the primary and alternate keys in "Bindings → List → Push both sticks inward"; the F2 quick reference shows the actual keys. If T is already in use in an older profile, the existing binding is kept.
- In "Feel → In-game calibration", choose horizontal or vertical, then click "Return to game and start test". Press Space to save as soon as the camera starts moving; the arrow keys pause the sweep for fine adjustment. Auto-calibration turns the camera and takes about 20 seconds. Both tests can be cancelled with Esc.
- "Advanced → Measure input latency" measures the time from sending stick input to frame presentation. When frame generation is running, you can compare readings with frame generation off and on.

## Implementation conventions

- Uses an opaque Qt tool window that follows the main window. Position and size are updated together. While dragging the left edge, the width is previewed first and applied on release, so the video area is updated only once.
- The panel, in-game hints and quick reference share the controller icons, keycaps and theme colours. The compact controller diagram always shows assigned keys; longer combinations or alternate keys can be viewed on hover, and the list expands the full primary and alternate keys. Interactive controls have visible keyboard focus and screen reader labels.
- Layouts reuse the existing profile JSON. Creating, renaming, deleting and saving are handled by the input module. Rebinding keeps the existing feel settings and unrecognised profile fields. Keyboard and mouse recording targets the panel window, while game mode still targets the video window.
