import { test } from "node:test"
import assert from "node:assert/strict"
import { isSubmitShortcut, submitOnShortcut } from "./submitShortcut.ts"

const plain = { key: "Enter", metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, isComposing: false, repeat: false }
const keys = (changes: Partial<typeof plain>) => ({ ...plain, ...changes })

test("Ctrl+Enter", () => {
  assert.equal(isSubmitShortcut(keys({ ctrlKey: true })), true)
})

test("Cmd+Enter", () => {
  assert.equal(isSubmitShortcut(keys({ metaKey: true })), true)
})

test("Enter alone", () => {
  assert.equal(isSubmitShortcut(plain), false)
})

test("with Shift", () => {
  assert.equal(isSubmitShortcut(keys({ shiftKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ ctrlKey: true, shiftKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ metaKey: true, shiftKey: true })), false)
})

test("with Alt, which AltGr reports together with Ctrl", () => {
  assert.equal(isSubmitShortcut(keys({ altKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ ctrlKey: true, altKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ metaKey: true, altKey: true })), false)
})

test("other keys", () => {
  assert.equal(isSubmitShortcut(keys({ key: "a", ctrlKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ key: "s", metaKey: true })), false)
  assert.equal(isSubmitShortcut(keys({ key: " ", ctrlKey: true })), false)
})

test("while an input method composes", () => {
  assert.equal(isSubmitShortcut(keys({ ctrlKey: true, isComposing: true })), false)
  assert.equal(isSubmitShortcut(keys({ metaKey: true, isComposing: true })), false)
})

test("a key held down", () => {
  assert.equal(isSubmitShortcut(keys({ ctrlKey: true, repeat: true })), false)
  assert.equal(isSubmitShortcut(keys({ metaKey: true, repeat: true })), false)
})

// An event as a textarea's keydown gives it, counting what the handler does.
function press(changes: Partial<typeof plain>, inForm = true) {
  const calls = { prevented: 0, submitted: 0 }
  const form = { requestSubmit: () => { calls.submitted += 1 } }
  const event = { ...keys(changes), preventDefault: () => { calls.prevented += 1 }, target: { form: inForm ? form : null } }
  submitOnShortcut(event as unknown as KeyboardEvent)
  return calls
}

test("the shortcut submits the field's form once, and prevents the default", () => {
  assert.deepEqual(press({ ctrlKey: true }), { prevented: 1, submitted: 1 })
  assert.deepEqual(press({ metaKey: true }), { prevented: 1, submitted: 1 })
})

test("anything else submits nothing, and leaves the key to the field", () => {
  const nothing = { prevented: 0, submitted: 0 }
  assert.deepEqual(press({}), nothing)
  assert.deepEqual(press({ shiftKey: true }), nothing)
  assert.deepEqual(press({ ctrlKey: true, altKey: true }), nothing)
  assert.deepEqual(press({ key: "a", ctrlKey: true }), nothing)
  assert.deepEqual(press({ ctrlKey: true, isComposing: true }), nothing)
  assert.deepEqual(press({ ctrlKey: true, repeat: true }), nothing)
})

test("a field outside a form", () => {
  assert.deepEqual(press({ ctrlKey: true }, false), { prevented: 1, submitted: 0 })
})
