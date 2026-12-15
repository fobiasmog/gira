# The result of one tool call of a request (spec run-logs, "Tool results of
# a request"; add-tool-results-to-run-log design.md, decision 6), by the
# call's id: where its text is in the request's ToolResultFile, how many
# characters it holds, and whether the call failed and the result was cut.
# Added by ChangeRequest#add_output! only, and deleted with the request.
class RequestToolResult < ApplicationRecord
  # The call ids a worker may send (design.md, decision 7).
  CALL_ID_FORMAT = /\A[A-Za-z0-9_-]{1,100}\z/

  belongs_to :change_request

  # The result's text, or nil when its file cannot be read.
  def text
    ToolResultFile.new(change_request).read(offset, length)
  end
end
