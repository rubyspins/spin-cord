# frozen_string_literal: true

require "net/http"
require "openssl"
require "uri"

module SpinCord
  # The status and raw body of an HTTP response.
  class Answer
    attr_reader :status, :body

    def initialize(status, body)
      @status = status.to_i
      @body = body.to_s
    end
  end

  # The default HTTP transport. Requests use the system TLS trust store.
  class Transport
    def initialize(timeout = 10) = @timeout = timeout

    def request(method, url, headers, body)
      uri = URI(url)
      request = Net::HTTPGenericRequest.new(method, !body.empty?, method != "HEAD", uri.request_uri, headers)
      request.body = body unless body.empty?
      answer = connection(uri).request(request)
      Answer.new(answer.code.to_i, answer.body.to_s)
    end

    private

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
