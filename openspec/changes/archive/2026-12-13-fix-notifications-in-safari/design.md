## Context

`AppShell.vue` mounts `AppToast.vue` once for the whole app. Its region `.toasts` is a `popover="manual"` element shown on mount, so the toasts sit in the top layer above modal dialogs. The region is also the polite live region. Its styles:

```css
.toasts {
  position: fixed;
  inset: auto var(--space-4) var(--space-4) auto;
  display: grid;
  gap: var(--space-2);
  inline-size: min(400px, 100vw - 2 * var(--space-4));
  overflow: visible;
  background: none;
  pointer-events: none;
}
```

The component sets no height, so the region's height comes from the browser's default styles for `[popover]` (`inset: 0; width: fit-content; height: fit-content; margin: auto`). The reset in `styles/base.css` clears only the margin, padding, border and colour. Each toast (`.toast`) sets `pointer-events: auto`.

The region is a grid with the default `align-content: normal`, which a grid treats as `stretch`. Its implicit rows are `auto` and are stretched to fill the region, and each toast stretches to fill its row. So a toast is only as tall as its message only while the region is exactly as tall as its toasts. In Chrome the region gets that height. In Safari it gets the height of the window, so a single toast fills the window from top to bottom.

What we know and what we assume:
- The bug was reported in Safari, and the layout is correct in Chrome. Version and platform were not given.
- We have not reproduced it. The system tests run on headless Chrome. Safari 26.6 is installed on the runner, but Safari's remote automation is off.
- The most likely cause is the block-axis intrinsic keyword `height: fit-content` from the default popover styles on a fixed-position box: Safari sizes the region to the window instead of to its content. We have not confirmed this. The decisions below remove the region's dependence on that keyword and also stop the stretching, so they do not depend on the exact cause.

## Goals / Non-Goals

**Goals:**
- Each toast is as tall as its message in Chrome, Firefox and Safari, however tall the browser makes the region.
- A test in the Chrome suite that fails on today's styles when the region is taller than its toasts.

**Non-Goals:**
- Changing the toasts' look, width, position or timing, or the region's popover and live-region behaviour.
- Adding Safari or WebKit to the system test suite.

## Decisions

1. **The region's height is `block-size: auto`, set by the component.** This replaces the default `height: fit-content` for popovers. For a fixed-position box whose top is `auto` and whose bottom is set, an `auto` height is the height of its content in every engine (the CSS 2.1 rules for absolutely positioned boxes). So the region's height no longer depends on how a browser handles `fit-content` in the block axis.
   - Alternative: `block-size: fit-content`, as suggested during exploration. That is already the default value, so it would change nothing in a browser that mishandles it.
   - Alternative: `max-content`. It is the same kind of keyword, with the same risk.
   - Alternative: a fix in the reset (`[popover] { block-size: auto }`) for every popover. Menus (`AppMenu.vue`, `popover="auto"`) set their own position and are not reported broken. A global rule would change their layout without need, so the fix stays in the toast component.

2. **The toasts are packed at the bottom: `align-content: end`.** The rows no longer stretch. If a browser still makes the region taller than its toasts, the toasts keep their own height and sit at the bottom edge, where the newest one already is. The region has `pointer-events: none`, so an empty strip above the toasts would not block clicks.
   - Alternative: `align-items: start` on the toasts. It stops a toast from filling its row but not the rows from stretching, so several toasts would spread out over the region.
   - Alternative: change the region from grid to flex. That is a larger change for the same effect.

3. **No height limit for the region.** Toasts close after five seconds, and a repeated message replaces the earlier one, so the stack stays short. A height limit with `overflow: visible` would let the toasts overflow below the window's bottom edge. With scrolling, the region would need to take clicks and would change the live region's behaviour.

4. **The test reproduces the stretching in Chrome.** In `test/system/ui_components_test.rb`, on the component fixture page:
   - Show one toast and record its height. Check that the region's top edge is at the toast's top edge and its bottom-right corner is at the window's corner, minus the spacing.
   - Make the region taller than the window through its inline style (`min-block-size: 100vh`). Check that the toast keeps its height and its bottom edge, and that `document.elementFromPoint` above the toast, inside the region, does not hit the region.
   - Show two toasts and check that the newest is at the bottom and that each is as tall as one toast.
   - With today's styles, the second check fails: the grid stretches the toast to the window's height. This makes the test the regression guard for what Safari did.
   - Setting a style through the CSSOM is allowed under the strict CSP (spec `web-client`, "Strict CSP compatibility").

5. **The Safari check is manual.** Someone checks the fix in the latest Safari on macOS, and on iOS if possible: one toast and two toasts, on the fixture page and after a real save. They post the result in the change's thread. If someone turns on Safari's remote automation on the runner (`safaridriver --enable`, which needs an administrator), the agent can run the same check once through Selenium. Either way, it stays out of the suite.

## Risks / Trade-offs

- [The cause in Safari is not confirmed] → Decisions 1 and 2 each fix the symptom on their own: one gives the region the height of its content, the other keeps the toasts from stretching in a taller region. The manual check in Safari comes before archiving.
- [A taller, invisible region could hide something] → The region already has `pointer-events: none` and no background. The test checks that the page behind it can be clicked.
- [No visible change in Chrome] → Chrome already sizes the region to its content, so `block-size: auto` and `align-content: end` give the same layout there. The existing toast test and the new one cover it.

## Open Questions

- Which Safari version and platform show the bug? The answer only decides where the manual check is done, not the fix.
