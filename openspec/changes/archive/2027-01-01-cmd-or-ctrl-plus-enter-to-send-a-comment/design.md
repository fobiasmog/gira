# Design

## Context

A new comment is written in one place: `app/frontend/components/task/CommentForm.vue`, used by `TaskPage.vue` (`<CommentForm :post="postComment" />`) and `ChangePage.vue` (`<CommentForm v-model:body="draft" :post="postComment" :note="replyNote" />`). A comment is edited in one place too: the form inside `app/frontend/components/task/CommentItem.vue` (`<form v-if="editing" @submit.prevent="submit">`), used by both pages.

Both forms run their `submit()` on the form's `submit` event:

- `CommentForm.submit()` returns early for blank text or attachment problems, but not while `busy`: today only the button's `disabled` (`busy || !body.trim() || problems.length > 0`) stops a second post.
- `CommentItem.submit()` returns early for a blank draft or a missing `save`, but not while `busy` either: only `:disabled="busy"` on "Save" stops a second save. It has no `catch`: the pages' `saveComment` shows the failure (`ui.fail`) and throws again, so that the form stays open.

Both fields are `AppTextarea` (`components/ui/AppTextarea.vue`), whose single root element is the `<textarea>`, so a listener put on `<AppTextarea>` falls through to the textarea. A browser does not submit a form on Enter in a textarea, with or without modifiers, so the shortcut needs a key handler.

Frontend unit tests are `node --test` over `app/frontend/**/*.test.ts` (`pnpm test`): they cover plain `.ts` modules, not `.vue` components, and are left out of `tsconfig.json`. Behaviour of components is covered by system tests (`test/system/*.rb`, Capybara with Selenium and headless Chrome), which need a build of the client first: `pnpm exec vite build --mode test` (see `test/application_system_test_case.rb`). Run it again after every change under `app/frontend/`, or the tests exercise the old build.

## Goals / Non-Goals

**Goals:**
- Cmd+Enter and Ctrl+Enter submit the comment form and the edit form of a comment, on both pages, through the path their buttons take.

**Non-Goals:**
- Any other form: the idea form and the new-change dialog (`AppTextarea` too), description editors.
- Detecting the platform, a list of shortcuts, or a way to change them.
- Escape to cancel an edit.

## Decisions

- **One helper, `app/frontend/composables/submitShortcut.ts`**, with two exports:
  - `isSubmitShortcut(event: Pick<KeyboardEvent, "key" | "metaKey" | "ctrlKey" | "altKey" | "shiftKey" | "isComposing" | "repeat">): boolean`: true when `key === "Enter"`, `metaKey || ctrlKey`, and none of `altKey`, `shiftKey`, `isComposing`, `repeat`. `isComposing`: an input method that confirms text with Enter must not post. `altKey`: AltGr reports Ctrl+Alt. `repeat`: a held key submits once.
  - `submitOnShortcut(event: KeyboardEvent): void`: when `isSubmitShortcut(event)`, calls `event.preventDefault()` and then `requestSubmit()` on the form of the field (`(event.target as HTMLTextAreaElement).form?.requestSubmit()`).

  Both are plain functions, testable with `node --test` as `dragMath.ts` is; `submitOnShortcut` with a hand-made event object whose `target.form.requestSubmit` counts its calls.
- **`requestSubmit()` rather than calling each component's `submit()`.** It fires the form's `submit` event, so the existing `@submit.prevent="submit"` runs: one path for button and shortcut, including how a failed save is reported, and the same one-line `@keydown="submitOnShortcut"` on the `<AppTextarea>` of both forms. It is in every supported browser (spec `web-client`, "Supported browsers"). Alternative: a handler in each component that calls `submit()`; rejected, since a rejected promise of `CommentItem.submit()` would then go unhandled unless the handler returned it. Alternative: the listener inside `AppTextarea`; rejected, since `AppTextarea` is also used where no shortcut is wanted.
- **`requestSubmit()` does not look at the button's `disabled`**, so each `submit()` gets `busy.value` added to its early return: `CommentForm.submit()` (`if (busy.value || !body.value.trim() || problems.value.length) return`) and `CommentItem.submit()` (`if (busy.value || !draft.value.trim() || !props.save) return`). With that, the shortcut does nothing whenever the button is disabled, and a double press posts once.
- **Either modifier on every platform**, rather than Cmd on Mac and Ctrl elsewhere: no user-agent sniffing, and Ctrl+Enter does nothing else in a textarea on a Mac.
- **Hint.** A new message `task.commentShortcut` (en: "Ctrl+Enter or Cmd+Enter posts the comment.", ru: "Ctrl+Enter или Cmd+Enter отправляет комментарий.") is shown after `task.commentHint`, separated by a space, in the `:hint` of the comment form's `AppField`, which is also the textarea's description for assistive technology. "Cmd" is written out rather than "⌘", which screen readers other than VoiceOver read badly or not at all. `i18n.test.ts` compares the keys of the two languages, so both files get the key. The edit form has no `AppField` and no hint, and keeps it that way.
- **`aria-keyshortcuts="Control+Enter Meta+Enter"`** on the "Post comment" button and on the "Save" button of the edit form, so that the shortcut is announced with the button.
- **Change page.** The shortcut submits `CommentForm`, so it posts through its `post` as the button does: it creates a comment (and a reply request where a comment would), and never presses the step button that would send the text with a request.

## Risks / Trade-offs

- [A member presses the shortcut by accident and posts a half-written comment] → The comment can be edited or deleted by its author, as today.
- [Selenium's `:meta` is the Command key on a Mac and the Windows key elsewhere] → The event carries `metaKey` in both cases, which is all the helper reads. The system tests use `[:control, :enter]` and `[:meta, :enter]` on different pages, and the unit test covers both modifiers whatever the driver does. Should a driver not set `metaKey`, keep Ctrl in the system tests and leave Cmd to the unit test.
- [Two key presses in a system test may both arrive after the first post was answered] → The field is empty by then, so the second press does nothing: the "Pressed twice" test expects exactly one comment either way.
