# frozen_string_literal: true

require "openssl"

module SpinCord
  # Ed25519 verification of the timestamp header followed by the exact request bytes.
  module Interaction
    HEADER = ["302a300506032b6570032100"].pack("H*").freeze

    def self.signed?(key, signature, timestamp, body)
      return false unless timestamp.is_a?(String) && !timestamp.empty? && body.is_a?(String)
      return false unless hex?(key, /\A[0-9a-fA-F]{64}\z/) && hex?(signature, /\A[0-9a-fA-F]{128}\z/)

      public_key = OpenSSL::PKey.read(HEADER + [key].pack("H*"))
      public_key.verify(nil, [signature].pack("H*"), timestamp.b + body.b)
    rescue OpenSSL::PKey::PKeyError
      false
    end

    def self.hex?(value, pattern) = value.is_a?(String) && value.b.match?(pattern)
    private_class_method :hex?
  end
end
