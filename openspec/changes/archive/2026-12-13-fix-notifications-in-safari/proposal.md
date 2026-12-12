## Why

In Safari, the toasts in the bottom-right corner (for example "Changes saved" or an error after a failed save) stretch to the full height of the window. In Chrome they are only as tall as their message. The `web-client` spec promises full support for the latest two Safari versions, but no spec says how toasts should look, and no test checks their size.

## What Changes

- **Toasts stay as tall as their message in every supported browser.** The toast region in the bottom-right corner takes its height from its toasts, whatever height the browser gives a popover by default. The toasts are packed at the bottom edge, so a toast never stretches even if a browser makes the region taller. This is a CSS-only fix in the toast component.
- **A system test guards the layout.** It shows one toast and then two on the component fixture page and checks that each toast is only as tall as its message and sits at the bottom-right corner. It then makes the region taller than the window, as Safari does, and checks that the toasts still keep their height and that the page behind the region stays clickable. The suite runs on headless Chrome only, so the last part is how it reproduces the Safari layout.
- **Toasts get a requirement in the `web-client` spec**: where they appear, their size, that they leave the rest of the window usable, how they close, and that they are announced. The toasts already work this way in Chrome.

Not included:
- other changes to how toasts look (colours, width, position, animation) or how long they stay;
- a height limit or scrolling for a stack of many toasts: toasts close after five seconds, and a repeated message replaces the earlier one;
- running the system tests in Safari or WebKit: the suite stays on headless Chrome, and the fix is checked in Safari by hand.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-client`: a new requirement, "Toast notifications": toasts appear in the bottom-right corner, each only as tall as its message in every supported browser, leave the rest of the window visible and clickable, close by themselves or with their close button, and are announced politely.

## Impact

- Web client: the styles of `app/frontend/components/ui/AppToast.vue`. No change to the store, the markup or the API.
- Tests: `test/system/ui_components_test.rb`.
- Manual check: the fix needs a check in Safari, because the system tests run on headless Chrome and the bug only shows in Safari.
