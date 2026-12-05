class Provider::MetalpriceApi < Provider
  Error = Class.new(Provider::Error)
  Quote = Data.define(:metal, :currency, :price_per_gram, :quoted_on, :source) do
    def estimated?(on)
      quoted_on != on
    end
  end
  TROY_OUNCE_GRAMS = BigDecimal("31.1034768")

  def initialize(api_key: ENV["METALPRICE_API_KEY"], max_retries: 1)
    @api_key = api_key
    @max_retries = max_retries
  end

  def configured?
    @api_key.present?
  end

  def fetch_quotes(on:, currency:)
    with_provider_response do
      raise Error, "Metal pricing is not configured" unless configured?
      raise Error, "Invalid quote request" unless on.instance_of?(Date) && on <= Date.current && currency.match?(/\A[A-Z]{3}\z/)

      path = on == Date.current ? "latest" : on.iso8601
      response = client.get(path, base: currency, currencies: "XAU,XAG")
      body = JSON.parse(response.body, decimal_class: BigDecimal)
      unless body.is_a?(Hash) && body["success"] == true && body["base"] == currency && body["timestamp"].is_a?(Numeric)
        code = body.is_a?(Hash) && body.dig("error", "code")
        raise Error.new("Metal pricing request failed", failure_code: [ 104, 105 ].include?(code) ? :rate_limited : :invalid_response)
      end
      quoted_on = Time.at(body.fetch("timestamp").to_i).utc.to_date
      raise Error, "Metal quote is outside the requested window" unless quoted_on.between?(on - 7, on)

      rates = body.fetch("rates")
      raise Error, "Invalid metal rates" unless rates.is_a?(Hash)

      quotes = { gold: "XAU", silver: "XAG" }.filter_map do |metal, symbol|
        rate = Zakat::Contract.decimal(rates[symbol].to_s)
        next unless rate&.positive?

        # XAU/XAG are ounces per base-currency unit, not currency per ounce.
        [ metal, Quote.new(metal:, currency:,
          price_per_gram: 1 / rate / TROY_OUNCE_GRAMS, quoted_on:, source: "MetalpriceAPI") ]
      end.to_h
      raise Error, "No valid metal rates" if quotes.empty?

      quotes
    end
  end

  private
    def client
      @client ||= Faraday.new(url: "https://api.metalpriceapi.com/v1/") do |faraday|
        faraday.options.open_timeout = 2
        faraday.options.timeout = 4
        faraday.request :retry, max: @max_retries, interval: 0.2, backoff_factor: 2,
          retry_statuses: [ 502, 503, 504 ],
          exceptions: Faraday::Retry::Middleware::DEFAULT_EXCEPTIONS + [ Faraday::ConnectionFailed ]
        faraday.response :raise_error
        faraday.headers["X-API-KEY"] = @api_key
        faraday.headers["Accept"] = "application/json"
      end
    end

    def default_error_transformer(error)
      code = if error.is_a?(Faraday::TooManyRequestsError)
        :rate_limited
      elsif error.respond_to?(:failure_code)
        error.failure_code
      else
        :unreachable
      end
      Error.new("Metal pricing could not be refreshed", failure_code: code)
    end
end
