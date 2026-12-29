# frozen_string_literal: true

require "json"
require_relative "limits"
require_relative "messages"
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

    class RateLimited < Error
      attr_reader :retry_after

      def initialize(seconds, code = nil)
        @retry_after = seconds
        super(429, code)
      end
    end

    def initialize(token, api: API, transport: Transport.new)
      @limits = Limits.new
      @lock = Mutex.new
      @token = token
      @api = api
      @transport = transport
    end

    def inspect = "#<SpinCord::Client>"
    alias to_s inspect

    def token? = !@token.empty?

    def call(method, path, body = nil) = perform(method, path, body, token?)

    def perform(method, path, body, authenticated)
      headers = { "user-agent" => USER_AGENT }
      headers["authorization"] = "Bot #{@token}" if authenticated
      headers["content-type"] = "application/json" unless body.nil?
      payload = body.nil? ? "" : JSON.generate(body)
      answer = @lock.synchronize { request(method, path, headers, payload) }
      decode(answer.status, answer.body)
    rescue JSON::GeneratorError
      raise Error.new(0), cause: nil
    end

    private :perform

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
      route = @limits.route(method, path)
      ATTEMPTS.times do |attempt|
        wait = @limits.remaining(route)
        raise RateLimited, wait if wait > MAX_WAIT

        sleep wait if wait.positive?
        answer = send_once(method, path, headers, payload)
        delay = @limits.record(route, answer)
        return answer unless answer.status == 429

        raise RateLimited.new(delay, Client.refusal(429, answer.body).code) if delay > MAX_WAIT || attempt == ATTEMPTS - 1
      end
      raise Error, 429
    end

    def send_once(method, path, headers, payload)
      answer = @transport.request(method, @api + path, headers, payload)
      return answer if answer.is_a?(Answer)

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
  end
end
