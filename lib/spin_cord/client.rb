# frozen_string_literal: true

require "json"
require_relative "transport"
require_relative "version"

module SpinCord
  # JSON calls to Discord's bot API.
  class Client
    API = "https://discord.com/api/v10"
    USER_AGENT = "DiscordBot (https://github.com/rubyspins/spin-cord, #{VERSION})".freeze
    ATTEMPTS = 3
    MAX_WAIT = 5.0
    UNREACHABLE = [50_007, 50_278].freeze

    # A failed API call, with HTTP status (0 when no response arrived) and optional Discord code.
    class Error < StandardError
      attr_reader :status, :code

      def initialize(status, code = nil)
        @status = status
        @code = code
        super(code ? "Discord API failed (HTTP #{status}, code #{code})" : "Discord API failed (HTTP #{status})")
      end
    end

    # The recipient cannot receive a message from the bot.
    class Unreachable < Error; end

    def initialize(token, api: API, transport: Transport.new)
      @token = token
      @api = api
      @transport = transport
    end

    def inspect = "#<SpinCord::Client>"
    alias to_s inspect

    def token? = !@token.empty?

    def call(method, path, body = nil)
      headers = { "authorization" => "Bot #{@token}", "user-agent" => USER_AGENT }
      headers["content-type"] = "application/json" unless body.nil?
      payload = body.nil? ? "" : JSON.generate(body)
      answer = request(method, path, headers, payload)
      decode(answer.status, answer.body)
    rescue JSON::GeneratorError
      raise Error.new(0), cause: nil
    end

    # Classify a failed response from a recorded request.
    def self.refusal(status, body)
      record = JSON.parse(body)
      code = record["code"] if record.is_a?(Hash)
      return Error.new(status) unless code.is_a?(Integer)

      UNREACHABLE.include?(code) ? Unreachable.new(status, code.to_i) : Error.new(status, code.to_i)
    rescue JSON::ParserError
      Error.new(status)
    end

    private

    def request(method, path, headers, payload)
      answer = send_once(method, path, headers, payload)
      (ATTEMPTS - 1).times do
        break unless answer.status == 429

        sleep retry_wait(answer.body)
        answer = send_once(method, path, headers, payload)
      end
      answer
    end

    def send_once(method, path, headers, payload)
      answer = @transport.request(method, @api + path, headers, payload)
      Answer.new(answer.status, answer.body)
    rescue StandardError
      raise Error.new(0), cause: nil
    end

    def decode(status, body)
      return if status == 204

      raise self.class.refusal(status, body) unless status >= 200 && status < 300

      JSON.parse(body)
    rescue JSON::ParserError
      raise Error.new(status), cause: nil
    end

    def retry_wait(body)
      record = JSON.parse(body)
      seconds = record["retry_after"] if record.is_a?(Hash)
      return 1.0 unless seconds.is_a?(Integer) || seconds.is_a?(Float)

      # Spinel versions supported by this gem do not consistently implement Float#clamp.
      [[seconds.to_f, 0.0].max, MAX_WAIT].min # rubocop:disable Style/ComparableClamp
    rescue JSON::ParserError
      1.0
    end
  end
end
