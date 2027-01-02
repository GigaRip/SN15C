# SN-15C

A macOS emulator of the Hewlett-Packard HP-15C Advanced Programmable Scientific calculator, written in SwiftUI.

![The SN-15C showing π](Screenshots/front.png)

SN-15C is an independent reimplementation, written from scratch from the HP-15C Owner's Handbook. It contains no HP ROM, firmware or other HP code, and it is not a product of, or affiliated with, Hewlett-Packard.

## What it does

- **Arithmetic.** RPN stack with LSTx, and true decimal arithmetic with a ten-digit mantissa and two-digit exponent, as on the real machine, rather than binary floating point. FIX, SCI and ENG display, with overflow blinking the display until it is cleared.
- **Functions.** Logarithms, powers, trigonometry in degrees, radians and grads, hyperbolics, polar and rectangular conversion, hours and degrees conversions, percentages, factorial and gamma, permutations and combinations, and random numbers.
- **Statistics.** Accumulation in R2 to R7, mean, standard deviation, linear regression, the linear estimate and the correlation coefficient.
- **Complex mode.** The parallel imaginary stack, `I`, `(i)` and `Re≷Im`, and complex results from every function the real machine extends to complex numbers.
- **Matrices.** The five matrices A to E, dimensioned from shared memory; element entry by R0 and R1 with User mode stepping, or by the stack; addition, subtraction, multiplication, inversion and solving linear systems by LU decomposition; and the ten MATRIX functions, with the complex-matrix transformations.
- **Programming.** Keystroke programs with the 25 labels, GTO and GSB (direct and through the Index register), subroutines seven deep, the conditional tests, flags, DSE and ISG loops, PSE and User mode. Programs can be edited, single-stepped and back-stepped.
- **SOLVE and ∫.** Root finding and numerical integration of a keyed-in function, from the keyboard or in a program.
- **Memory.** The real machine's allocation of 67 registers between data storage, programs, matrices, the imaginary stack, SOLVE and ∫, with `DIM (i)` and the MEM display.
- **Display.** A seven-segment LCD drawn from the dimensions on the display's engineering drawing, with annunciators and the `running` flash.
- **Continuous memory.** The calculator's state is saved between launches.

## Requirements

- macOS 15 or later
- Xcode 16 or later to build

## Building

Open `SN15C.xcodeproj` in Xcode and run the `SN15C` scheme.

From the command line:

```bash
xcodebuild -project SN15C.xcodeproj -scheme SN15C -derivedDataPath build build
```

```bash
xcodebuild -project SN15C.xcodeproj -scheme SN15C -derivedDataPath build test
```

The built app is `build/Build/Products/Debug/SN-15C.app`.

## Using it

Click the keys as you would press them. The gold `f` and blue `g` keys select the gold legend above a key and the blue legend on its front face.

Keys can be held down, and holding matters as it does on the real machine:

- MEM, the mantissa display (CLEAR PREFIX), the imaginary part shown by `(i)`, and the row and column of a matrix element stay up for as long as the key is held.
- In Run mode, SST, R/S, GSB and the label keys show their display while held and act when released.
- In Program mode, SST and BST keep stepping through the program while held.

The window has no title bar:

- **Move it** by dragging the case.
- **Right-click** the case for About, Hide, Key Click, Size and Quit. Key Click gives each key press a click; it is off until you turn it on.
- **Resize it** from the View menu, or from Size in the right-click menu. Actual Size (Cmd-0) makes the calculator as wide on the screen as a real HP-15C is on the desk, 128 mm, going by the physical size the display reports. The other sizes run from 50% to 300% of that, and Larger (Cmd-+) and Smaller (Cmd--) step through them. A size is a physical one, so the calculator stays that size when it moves to a display with larger or smaller points. Sizes too large for the display are dimmed. The calculator starts at Actual Size.
- **Quit** with Cmd-Q or Cmd-W.
- **Turn it over** by clicking the `sn` badge to see the quick-reference label on the back. Click the back to turn it face up.

![The back of the SN-15C, with its quick-reference label](Screenshots/back.png)

### Keyboard

| Mac key | Calculator key |
|---|---|
| `0`–`9` | digit keys |
| Return | ENTER |
| Delete | ← |
| Space | R/S |
| `+` `-` `*` `/` | + − × ÷ |
| `.` | decimal point |
| `E` | EEX |
| `N` | CHS |
| `F` `G` | the f and g prefix keys |
| `S` `R` | STO and RCL |

A key held down on the keyboard behaves as it does when held with the mouse.

To show numbers as `1.234,50` rather than `1,234.50`, switch the calculator off, then hold ON down with the mouse, press `.` on the keyboard and keep it down, let go of ON, and let go of `.`. The same again switches back. To reset Continuous Memory, do the same with `-` in place of `.`: the display shows `Pr Error`. To light every segment and annunciator, as the self-test does, do the same with `*` (Shift with 8, or the keypad's) in place of `.`; any key clears it.

![The SN-15C showing its self-test display, with every segment and annunciator lit](Screenshots/self-test.png)

## Where it differs from the real machine

SN-15C has been compared with the HP-15C's own firmware, running in a simulator, over 54,000 key sequences of every kind, more than 2.2 million key presses, and agrees on every display and every digit. Every worked example in the HP-15C Advanced Functions Handbook is a test as well (`AdvancedFunctionsHandbookTests`), and gives the displays the handbook prints. Of these, 6,400 are recorded in `SN15CTests/Fixtures` and replayed on every test run, with no need for the firmware; they hold only keys and the displays that resulted. SOLVE and ∫ take the same samples and leave the same stack, and every function, real or complex, is worked out by a transcription of the firmware's own thirteen-digit methods (`Firmware.swift`), so an answer is the original's even where the original is one out in the last digit.

What is left out or unchecked:

- ON × shows what the self-test ends on, every segment and annunciator lit, without testing anything. The keyboard test (ON ÷) and the low-battery indicator are left out.
- SOLVE inside ∫ and ∫ inside SOLVE agree on the 184 sequences the simulated firmware finished. Another 16 ran too long on it to compare.
- A key pressed while a program runs was compared at 420 moments in fourteen programs, eight of them SOLVE or ∫, with thirteen things done next at each, a second stop among them. All 5,227 cases that the simulated firmware finished agree, and the two stop before the same program lines. Another 233 ran too long on it to compare.
- None of it has been tried against a real HP-15C, only against its firmware.

## Layout

| Path | Contents |
|---|---|
| `SN15C/Calculator*.swift`, `Operation.swift` | The calculator engine: keys, stack, functions, matrices, programs. |
| `SN15C/Firmware.swift` | The HP-15C's own methods for its functions, real and complex, to thirteen digits. |
| `SN15C/DecimalFloat.swift`, `Extended.swift`, `DoubleDouble.swift` | Arithmetic. |
| `SN15C/*View.swift`, `KeyLayout.swift` | The calculator's face, keys, display and back. |
| `SN15C/FaceSize.swift` | The size setting: Actual Size from the display's physical size, and the Size menu. |
| `SN15CTests` | Tests drawn from the handbook's worked examples; `FirmwareTests`, which replays the firmware recordings in `Fixtures`; and `AppTests`, for the table of keys, the Mac keyboard shortcuts, the key click and what is kept between launches. |
| `Tools` | Scripts that render the app icon and these screenshots. |
| `build-release.sh` | Builds a signed copy for testing on another Mac without publishing. |
| `SN15C/CheckForUpdatesView.swift` | The Check for Updates menu item, backed by Sparkle. |
| `release.sh` | Builds, signs, notarizes and publishes a release. It needs a download host, which is not set up yet. |
| `packaging/` | The disk image background, volume icon renderer and release-notes stylesheet. |
| `ReleaseNotes/` | One file of release notes per version. |

## License

Licensed under either of the [MIT License](LICENSE-MIT) or the [Apache License, Version 2.0](LICENSE-APACHE), at your option.
