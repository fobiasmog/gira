# One line a worker printed while it worked on a request (spec run-logs,
# "Output of a request"; add-change-run-log design.md, decisions 4 and 5),
# as the worker sent it. stream is the worker process that printed it and
# seq its number there; lines are read back by id, the order Goalner
# received them. Added by ChangeRequest#add_output! only.
class RequestOutputLine < ApplicationRecord
  belongs_to :change_request
end
