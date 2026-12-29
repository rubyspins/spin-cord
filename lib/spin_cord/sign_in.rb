# frozen_string_literal: true

require "json"
require_relative "transport"

module SpinCord
  # Discord OAuth2 authorization-code sign-in, including embedded Activities.
  class SignIn
    API = "https://discord.com/api"
    AUTHORIZE = "https://discord.com/oauth2/authorize"

    class Error < StandardError
      attr_reader :status

      def initialize(status, message)
        @status = status
        super(message)
      end
    end

    class BadCredential < Error; end
    class Unavailable < Error; end
    class NotConfigured < Error; end

    def initialize(client_id, secret, api: API, authorize: AUTHORIZE, transport: Transport.new)
      @client_id = client_id
      @secret = secret
      @api = api
      @authorize = authorize
      @transport = transport
    end

    def inspect = "#<SpinCord::SignIn>"
    alias to_s inspect

    # The caller owns state generation and verification.
    def authorization_url(redirect_uri:, state:, prompt: nil)
      query = { "client_id" => @client_id, "redirect_uri" => redirect_uri, "response_type" => "code",
               "scope" => "identify", "state" => state }
      query["prompt"] = prompt if prompt
      "#{@authorize}?#{URI.encode_www_form(query)}"
    end

    def exchange(code, redirect_uri = nil, api: @api)
      raise NotConfigured.new(0, "Discord sign-in is not configured") if @client_id.empty? || @secret.empty?

      form = { "grant_type" => "authorization_code", "code" => code, "client_id" => @client_id, "client_secret" => @secret }
      form["redirect_uri"] = redirect_uri unless redirect_uri.nil?
      record = request("POST", "#{api}/oauth2/token", { "content-type" => "application/x-www-form-urlencoded" }, URI.encode_www_form(form))
      token = record["access_token"]
      return token if token.is_a?(String) && !token.empty? && identity_grant?(record)

      raise BadCredential.new(200, "Discord credential was refused")
    end

    def user(token, api: @api)
      record = request("GET", "#{api}/v10/users/@me", { "authorization" => "Bearer #{token}" }, "")
      id = record["id"]
      username = record["username"]
      return record if id.is_a?(String) && id.match?(/\A[0-9]+\z/) && username.is_a?(String) && !username.empty?

      raise BadCredential.new(200, "Discord credential was refused")
    end

    private

    def identity_grant?(record)
      scope = record["scope"]
      record["token_type"] == "Bearer" && scope.is_a?(String) && scope.split.include?("identify")
    end

    def request(method, url, headers, body)
      answer = send_once(method, url, headers, body)
      status = answer.status
      raise Unavailable.new(status, "Discord sign-in is unavailable") if status.zero? || status == 429 || status >= 500
      raise BadCredential.new(status, "Discord credential was refused") unless status >= 200 && status < 300

      record = JSON.parse(answer.body)
      return record if record.is_a?(Hash)

      raise Unavailable.new(status, "Discord sign-in returned an invalid response")
    rescue JSON::ParserError
      raise Unavailable.new(status, "Discord sign-in returned an invalid response"), cause: nil
    end

    def send_once(method, url, headers, body)
      answer = @transport.request(method, url, headers, body)
      Answer.new(answer.status, answer.body)
    rescue StandardError
      raise Unavailable.new(0, "Discord sign-in is unavailable"), cause: nil
    end
  end
end
