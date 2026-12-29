# frozen_string_literal: true

require "openssl"

module SpinCord
  # Ed25519 verification of the timestamp header followed by the exact request bytes.
  module Interaction
    HEADER = ["302a300506032b6570032100"].pack("H*").freeze

    def self.signed?(key, signature, timestamp, body)
      Verifier.new(key).signed?(signature, timestamp, body)
    rescue ArgumentError, OpenSSL::PKey::PKeyError
      false
    end

    # Parse one application key once for repeated requests.
    class Verifier
      def initialize(key)
        raise ArgumentError, "invalid application key" unless key.is_a?(String) && key.b.match?(/\A[0-9a-fA-F]{64}\z/)

        @key = OpenSSL::PKey.read(HEADER + [key].pack("H*"))
      end

      def signed?(signature, timestamp, body)
        return false unless timestamp.is_a?(String) && !timestamp.empty? && body.is_a?(String)
        return false unless signature.is_a?(String) && signature.b.match?(/\A[0-9a-fA-F]{128}\z/)

        @key.verify(nil, [signature].pack("H*"), timestamp.b + body.b)
      rescue OpenSSL::PKey::PKeyError
        false
      end
    end
  end
end
