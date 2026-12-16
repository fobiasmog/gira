require "application_system_test_case"

# Shared UI components on the test-only fixture page (spec web-client,
# "Accessibility baseline").
class UiComponentsTest < ApplicationSystemTestCase
  setup do
    sign_in users(:one).email_address, "correct horse battery"
    visit "/app/__fixtures/components"
    assert_selector "h1", text: "Component fixtures"
  end

  test "Escape closes a dialog and returns focus to the button that opened it" do
    click_button "New change"
    assert_selector "dialog[open]", text: "Change name"
    assert_equal "dialog", evaluate_script("document.activeElement.closest('dialog')?.tagName.toLowerCase()"),
      "focus moves into the dialog"
    assert evaluate_script(<<~JS), "the page behind the dialog is covered by the modal backdrop"
      (() => {
        const rect = document.querySelector("main h1").getBoundingClientRect()
        return document.elementFromPoint(rect.left + 2, rect.top + 2)?.closest("dialog") !== null
      })()
    JS

    find("dialog[open]").send_keys(:escape)

    assert_no_selector "dialog[open]"
    assert_equal "New change", evaluate_script("document.activeElement.textContent.trim()")
  end

  test "a backdrop click closes the dialog" do
    click_button "New change"
    assert_selector "dialog[open]"

    page.driver.browser.action.move_to_location(5, 5).click.perform

    assert_no_selector "dialog[open]"
  end

  test "a menu closes on an outside click and on Escape, and after choosing an item" do
    click_button "Options"
    assert_button "First option"
    assert_selector "button[aria-expanded=true]", text: "Options"

    find("h1").click
    assert_no_button "First option"
    assert_selector "button[aria-expanded=false]", text: "Options"

    click_button "Options"
    assert_button "Second option"
    find("body").send_keys(:escape)
    assert_no_button "Second option"

    click_button "Options"
    click_button "Second option"
    assert_no_button "Second option"
    assert_text "Picked: second"
  end

  test "a split button: choosing in its menu changes the button and presses nothing, with the mouse" do
    click_button "Ways to save"
    assert_selector "button[aria-current=true]", text: "Save", exact_text: true
    click_button "Save and send"

    assert_selector "button[aria-expanded=false][aria-label='Ways to save']"
    assert_text "Pressed: nothing"
    click_button "Save and send"
    assert_text "Pressed: send"
  end

  test "a split button works by keyboard, with visible focus, and focus returns to the arrow" do
    active = -> { evaluate_script("document.activeElement.getAttribute('aria-label') ?? document.activeElement.textContent.trim()") }
    outlined = -> { evaluate_script("document.activeElement.matches(':focus-visible') && getComputedStyle(document.activeElement).outlineStyle !== 'none'") }
    find_button("Save", exact: true).send_keys(:tab)
    assert_equal [ "Ways to save", true ], [ active.call, outlined.call ]

    page.driver.browser.action.send_keys(:enter).perform
    assert_selector "button[aria-expanded=true][aria-label='Ways to save']"
    page.driver.browser.action.send_keys(:tab).send_keys(:tab).perform
    assert_equal [ "Save and send", true ], [ active.call, outlined.call ]
    page.driver.browser.action.send_keys(:enter).perform

    assert_button "Save and send"
    assert_equal "Ways to save", active.call
    assert_text "Pressed: nothing"
  end

  test "a toast is announced through a polite live region" do
    click_button "Show toast"

    region = find("[role=status][aria-live=polite]")
    assert region.has_text?("Changes saved")
    assert evaluate_script("document.querySelector('[role=status]').matches(':popover-open')")

    within(region) { click_button "Close" }
    assert_no_text "Changes saved"
  end

  # Spec web-client, "Toast notifications". The toasts close after five
  # seconds, so each test measures soon after showing them.

  # The toast region's distance from the window's edges: var(--space-4).
  TOAST_SPACING = 16

  test "a toast sits in the bottom-right corner, only as tall as its message" do
    click_button "Show toast"
    assert_selector "[role=status] p", text: "Changes saved"

    layout = toast_layout
    toast = layout["toasts"].sole
    assert_in_delta layout["window"]["width"] - TOAST_SPACING, toast["right"], 1
    assert_in_delta layout["window"]["height"] - TOAST_SPACING, toast["bottom"], 1
    assert_in_delta toast["top"], layout["region"]["top"], 1, "the region is only as tall as its toast"
    assert_operator toast["height"], :<, 100, "the toast is only as tall as its message"
  end

  test "a toast keeps its height when the region is taller than the window" do
    click_button "Show toast"
    assert_selector "[role=status] p", text: "Changes saved"
    before = toast_layout["toasts"].sole

    # Safari gave the region the window's height; this forces it in Chrome.
    execute_script("document.querySelector('[role=status]').style.minBlockSize = '100vh'")

    layout = toast_layout
    assert_operator layout["region"]["height"], :>=, layout["window"]["height"], "the region is taller than the window"
    toast = layout["toasts"].sole
    assert_in_delta before["height"], toast["height"], 1, "the toast is not stretched"
    assert_in_delta before["bottom"], toast["bottom"], 1, "the toast stays at the bottom edge"

    x = (toast["left"] + toast["right"]) / 2
    y = toast["top"] - 40
    assert_operator y, :>, layout["region"]["top"], "the point is inside the region, above the toast"
    assert evaluate_script("document.elementFromPoint(#{x}, #{y})?.closest('[role=status]') === null"),
      "the page above the toast takes the click, not the region"
  end

  test "several toasts stack upward from the corner, the newest at the bottom" do
    click_button "Show toast"
    assert_selector "[role=status] p", text: "Changes saved"
    single = toast_layout["toasts"].sole["height"]

    click_button "Show error"
    assert_selector "[role=status] p", count: 2

    layout = toast_layout
    assert_equal [ "Changes saved", "Could not save" ], layout["toasts"].map { |toast| toast["text"] }
    saved, error = layout["toasts"]
    assert_operator saved["bottom"], :<=, error["top"], "the newest toast is below the earlier one"
    assert_in_delta layout["window"]["height"] - TOAST_SPACING, error["bottom"], 1
    assert_in_delta single, saved["height"], 1
    assert_in_delta single, error["height"], 1
  end

  private
    # The boxes of the toast region and of its toasts, in CSS pixels, and the
    # size of the window they are fixed to (without scroll bars).
    def toast_layout
      evaluate_script(<<~JS)
        (() => {
          const box = (element) => {
            const { top, right, bottom, left, height } = element.getBoundingClientRect()
            return { top, right, bottom, left, height }
          }
          const region = document.querySelector("[role=status]")
          return {
            window: { width: document.documentElement.clientWidth, height: document.documentElement.clientHeight },
            region: box(region),
            toasts: [...region.children].map((toast) => ({ ...box(toast), text: toast.firstElementChild.textContent.trim() }))
          }
        })()
      JS
    end
end
