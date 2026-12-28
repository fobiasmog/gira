require "ipaddr"
require "uri"

module GoalnerWorker
  # Goalner's address as the command-line tools take it from GOALNER_URL
  # (spec openspec-sync, "Only encrypted or local addresses"; spec gira-cli,
  # "Goalner address and token"; easy-project-adding design.md, decision 5):
  # https://, or http:// to this machine, so that a token never travels
  # unencrypted to another one. Names are compared as written, never
  # resolved. Ruby's standard library only.
  module Address
    # A refused address; its message says why.
    class Invalid < StandardError; end

    module_function

    # The address without a trailing slash, or Invalid.
    def check!(value)
      value = value.to_s.strip
      raise Invalid, "GOALNER_URL is not set: set it to Goalner's address, such as https://goalner.example.com, or http://localhost:3000 for a Goalner on this machine." if value.empty?

      uri = begin
        URI.parse(value)
      rescue URI::InvalidURIError
        nil
      end
      unless uri && %w[http https].include?(uri.scheme) && !uri.hostname.to_s.empty?
        raise Invalid, "GOALNER_URL must start with https://, or with http:// for a Goalner on this machine (localhost, 127.0.0.1 or ::1), such as https://goalner.example.com."
      end
      return value.chomp("/") if uri.scheme == "https" || local?(uri.hostname)

      raise Invalid, "GOALNER_URL reaches #{uri.hostname} over http://, so the token would travel unencrypted. A Goalner on another machine must be reached over https://; " \
        "http:// is only for localhost, 127.0.0.1 and ::1."
    end

    def local?(host)
      return true if host.casecmp?("localhost")

      IPAddr.new(host).loopback?
    rescue IPAddr::InvalidAddressError
      false
    end
  end
end
