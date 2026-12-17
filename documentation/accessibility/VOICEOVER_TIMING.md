# VoiceOver Timing Guide

VoiceOver delays are required so announcements remain understandable and do not overlap.

## Recommended delays

| Situation | Delay | Why |
|---|---:|---|
| State readout after action | `0.05s` | Wait for state updates from reducers |
| Move announcements | `0.30s` | Let VoiceOver queue the baseline announcement |
| Undo announcements | `0.30s` | After state update |
| Available moves after selection | `0.50s` | Wait for board-cell label to be spoken |
| End-of-game summary | `0.70s` | Allow UI to stabilize |
| End-of-game result | `0.50s` | Result label needs a stable render |
| AI announcement delay when VoiceOver is running | `2.0s` | Ensure existing announcements are finished |

## Implementation patterns

### Standard 300 ms delay

```swift
Task {
    await Task.sleep(for: .milliseconds(300))
    AccessibilityService.shared.announce(message: "Best move found")
}
```

### State update delay (50 ms)

```swift
store.dispatch(.didSelectSquare(position))
Task {
    await Task.sleep(for: .milliseconds(50))
    let newState = store.state
    AccessibilityService.shared.announce(message: newState.board.summary)
}
```

### AI delay

```swift
if AccessibilityService.shared.isEnabled {
    Task {
        await Task.sleep(for: .seconds(2))
        announceAIResult()
    }
} else {
    announceAIResult()
}
```

## Why these delays

Without a short delay, announcements can interrupt each other.
Common timeline:

1. User action.
2. Reducer updates state synchronously.
3. App sends one or more announcements quickly.
4. VoiceOver is still finishing prior speech.
5. Overlapping speech becomes unreadable.

Delays separate these stages so each announcement is coherent.

## Common mistakes

- No delay at all between reducer update and announcement.
- Very short delay with fast successive announcements.
- Emitting multiple announcements for one event.

Preferred pattern: one concise announcement per event.

## Runtime check

```swift
let isVoiceOverEnabled = UIAccessibility.isVoiceOverRunning
```

If VoiceOver is enabled, prefer longer grouped announcements and small delays between dependent UI updates.

## Game and replay checks

In live play, ranks appear inside the leftmost squares and files inside the
bottom squares. Verify both orientations. The corner labels must follow their
squares without intercepting taps. Replay keeps larger labels centered in
the outer margins. Both sets of labels are hidden from VoiceOver because
each square already carries its coordinate.

Run `ScreenshotTests.testBoardStaysInPlaceDuringCaptureAndReply` and check
that d5 stays fixed through Bxc6 and the reply. Record the screen and compare
all four board edges during the animations as XCTest can wait for the UI to
settle between queries. The thinking indicator and captured pieces must leave
both player panels the same height. `MoveAnimationTests` checks the panel
size at two widths from default text through the largest accessibility size.

At XXL, check that the player icons sit beside the names and that the three
commands share a row on an iPhone 15 Pro. Allow stacking when space runs out.
Run `ScreenshotTests.testHintSystem` in XXL to check that the first explanation
is visible above the play button in English, French and Italian. The sheet
opens at full height from XXL onward.

At accessibility text sizes, `ScreenshotTests.testGameBoard` checks for
clipped text before and after scrolling to the action buttons.

Run this test in XXL and at maximum text size on an iPhone 17 Pro simulator.
The native clipping audit temporarily changes Dynamic Type. Keep the same
scroll view when the layout switches between rows and stacks. Replacing it
after scrolling reproduced XCTest error −56 on the second audit. Verify that
all three commands fit on screen, then return to the default size and check
that a normal move and the game history still work.

`ScreenshotTests.testTactics` audits the replay, analyzed moments, summary and
alternative position in English, French and Italian. It also checks contrast
after switching back to the recorded move. Run it at the default text size
and the largest accessibility size. Check that the summary link wraps.

On an iPhone 14 Plus simulator in dark mode at the default text size, choose
the queen move to h4. The red glow around the king on e1 must stop at the edge
of the grid. Check the uniform background behind d, e and f and the legibility
of both axes. Previously the glow extended into the margin and the native
contrast audit flagged f. Keep the full audit on the alternative position.

At accessibility text sizes, the opening replay can extend behind the fixed
controls. The test repeats the contrast audit at overlapping positions down
to the moments button. For a covered label, it uses the move notation as
a reference to locate the full text in a visible screenshot and checks the
matching accessibility snapshot. The decorative axes are outside that tree.
An axis at the viewport edge can expose a thin strip of nearly white gutter.
Recheck it at full visibility only if the strip is less than a quarter of the
label height and every sampled pixel exceeds 235/255 in linear gray.

The extra pixel check requires at least 4.5 to 1 between the 5th and 95th
percentiles of linear gray inside the text frame. This estimate assumes a
solid background. Inspect the glyphs as well, especially the printed axes.
Keep the native audit for visible text and the full audits of the sheets.

With VoiceOver enabled, confirm each square speaks its coordinate once. Check
that unavailable transport controls are announced as disabled. Open the missed
move from the summary, switch between the two lines and listen for the selected
state. Dismiss the comparison and check that focus returns to the replay
without a duplicate announcement. Record the focused element, device, locale
and text size.

## Summary

1. Use short delays for state reads after dispatch.
2. Use a 300 ms delay for general game announcements.
3. Use 500 ms after piece selection before listing moves.
4. Use 2 seconds for AI speech coordination when VoiceOver is active.
5. Avoid multiple overlapping announcements.
