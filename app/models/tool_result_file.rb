# The file that holds the results of a request's tool calls
# (add-tool-results-to-run-log design.md, decision 6):
# <root>/<change id>/<request id>.gz under config.x.tool_results_root. It is
# only ever appended to, each result as its own gzip member, so that one
# result is read and inflated by its offset and length alone; the database
# indexes them (RequestToolResult). Bytes the index does not name, left by a
# crash or a rolled-back transaction, are never read.
class ToolResultFile
  class << self
    def root = Pathname(Rails.configuration.x.tool_results_root)

    # The directory of a change's result files, which goes with the change.
    def directory(change_id) = root.join(Integer(change_id).to_s)

    # Removes the result files of the change with change_id.
    def remove(change_id)
      FileUtils.rm_rf(directory(change_id))
    end

    # Removes the result files of requests of that change, by their ids, and
    # leaves those of its other requests.
    def remove_requests(change_id, request_ids)
      FileUtils.rm_f(request_ids.map { |request_id| directory(change_id).join("#{request_id}.gz") })
    end
  end

  attr_reader :path

  def initialize(request)
    @path = self.class.directory(request.change_id).join("#{request.id}.gz")
  end

  # Appends texts in one open, flushed and synced to disk before it
  # returns, and returns where each one went, as [offset, length] in bytes.
  # Writers of one request are serialised by its row lock.
  def append(texts)
    FileUtils.mkdir_p(path.dirname)
    File.open(path, "ab") do |file|
      offset = file.size
      spans = texts.map do |text|
        bytes = Zlib.gzip(text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace))
        file.write(bytes)
        [ offset, bytes.bytesize ].tap { offset += bytes.bytesize }
      end
      file.flush
      file.fsync
      spans
    end
  end

  # The text of the result at offset, length bytes long, as UTF-8, or nil,
  # reported, when it cannot be read: a missing file or bad bytes.
  def read(offset, length)
    bytes = File.open(path, "rb") do |file|
      file.seek(offset)
      file.read(length)
    end
    raise Zlib::DataError, "#{path} ends before #{offset + length}" unless bytes&.bytesize == length

    Zlib.gunzip(bytes).force_encoding(Encoding::UTF_8).scrub
  rescue SystemCallError, Zlib::Error => error
    Rails.error.report(error, handled: true, source: "tool_results")
    nil
  end
end
