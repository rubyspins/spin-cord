# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module SpinCord
  # The status and raw body of an HTTP response.
  class Answer
    attr_reader :status, :body, :headers

    def inspect = "#<SpinCord::Answer status=#{@status}>"

    def initialize(status, body, headers = {})
      @headers = headers
      @status = status.to_i
      @body = body.to_s
    end
  end

  # The default HTTP transport. Requests use the system TLS trust store.
  class Transport
    def initialize(timeout = 10, persistent: nil)
      @timeout = timeout
      @persistent = persistent
      @lock = Mutex.new
      @origin = ""
      @session = nil
    end

    def inspect = "#<SpinCord::Transport>"

    def close = @lock.synchronize { disconnect }

    def request(method, url, headers, body)
      uri = URI(url)
      request = Net::HTTPGenericRequest.new(method, !body.empty?, method != "HEAD", uri.request_uri, headers)
      request.body = body unless body.empty?
      answer = @persistent ? reuse(uri, request) : connection(uri).request(request)
      headers = {}
      answer.each_header { |name, value| headers[name.downcase] = value }
      Answer.new(answer.code.to_i, answer.body.to_s, headers)
    end

    private

    def reuse(uri, request)
      @lock.synchronize do
        origin = "#{uri.scheme}://#{uri.host}:#{uri.port}"
        disconnect if @origin != origin
        @origin = origin
        @session ||= connection(uri).start
        begin
          @session.request(request)
        rescue StandardError
          disconnect
          raise
        end
      end
    end

    def disconnect
      session = @session
      @session = nil
      session.finish if session&.started?
    end

    def connection(uri)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout
      http.read_timeout = @timeout
      http.write_timeout = @timeout
      http.max_retries = 0
      http
    end
  end
end
