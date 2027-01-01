// Cmd+Enter or Ctrl+Enter in a text field submits its form. Both work on
// every platform, so nothing here asks which one it is.

type Keys = Pick<KeyboardEvent, "key" | "metaKey" | "ctrlKey" | "altKey" | "shiftKey" | "isComposing" | "repeat">

// Not while an input method composes, which confirms its text with Enter; not
// with Alt, since AltGr reports Ctrl+Alt; and not for a key held down.
export function isSubmitShortcut(event: Keys): boolean {
  return event.key === "Enter" && (event.metaKey || event.ctrlKey) &&
    !event.altKey && !event.shiftKey && !event.isComposing && !event.repeat
}

// A keydown listener for a textarea. requestSubmit() fires the form's submit
// event, so the shortcut takes the path of the form's button. It does not look
// at whether that button is disabled: the form's handler has to.
export function submitOnShortcut(event: KeyboardEvent): void {
  if (!isSubmitShortcut(event)) return
  event.preventDefault()
  ;(event.target as HTMLTextAreaElement).form?.requestSubmit()
}
