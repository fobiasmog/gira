# Chrome 158 sometimes reports an element from a page that is navigating away as
# "unknown error: unhandled inspector error: ... Node with given id does not
# belong to the document" instead of as a stale element reference. Capybara
# retries a query whose elements went stale, but an unknown error ends the test,
# so a query that raced a page load failed AuthenticationTest's sign-up test on
# CI. This reports that one error as the stale element reference it is, so
# Capybara waits and finds the elements again. Drop it once ChromeDriver reports
# it as a stale element reference.
require "selenium-webdriver"

module ChromeStaleNode
  NODE_FROM_ANOTHER_DOCUMENT = "Node with given id does not belong to the document"

  private
    def execute(...)
      super
    rescue Selenium::WebDriver::Error::UnknownError => error
      raise unless error.message.include?(NODE_FROM_ANOTHER_DOCUMENT)
      raise Selenium::WebDriver::Error::StaleElementReferenceError, error.message
    end
end

Selenium::WebDriver::Remote::Bridge.prepend(ChromeStaleNode)
