class Zakat::MetalPrices
  def self.default_cache
    Rails.cache.is_a?(ActiveSupport::Cache::NullStore) ? (@local_cache ||= ActiveSupport::Cache::MemoryStore.new) : Rails.cache
  end

  def initialize(cache: self.class.default_cache, provider: Provider::MetalpriceApi.new)
    @cache = cache
    @provider = provider
  end

  def fetch(on:, currency:, refresh: false, cached_only: false)
    raise ArgumentError unless on.instance_of?(Date) && on <= Date.current && currency.to_s.match?(/\A[A-Z]{3}\z/)

    key = "zakat/metals/v1/#{currency}/#{on.iso8601}"
    quotes = cached_quotes(on, currency)
    return quotes if cached_only || !@provider.configured? || @cache.read("zakat/metals/cooldown")
    return quotes if @cache.read("#{key}/checked") && !refresh
    return quotes if @cache.read("#{key}/requested")

    # Failures are also cached, so refresh/navigation cannot exhaust the quota.
    @cache.write("#{key}/checked", true, expires_in: 10.minutes)
    @cache.write("#{key}/requested", true, expires_in: 30.seconds)
    response = @provider.fetch_quotes(on:, currency:)
    if response.success?
      quotes = response.data
      @cache.write(key, quotes, expires_in: 400.days)
      actual_date = quotes.values.first.quoted_on
      @cache.write("zakat/metals/v1/#{currency}/#{actual_date.iso8601}", quotes, expires_in: 400.days)
      ttl = quotes.size == 2 ? (on == Date.current ? 4.hours : 30.days) : 10.minutes
      @cache.write("#{key}/checked", true, expires_in: ttl)
      report_failure(on, currency, :partial_response) if quotes.size < 2
    else
      @cache.write("zakat/metals/cooldown", true, expires_in: 15.minutes) if response.error.failure_code == :rate_limited
      report_failure(on, currency, response.error.failure_code)
    end
    quotes
  end

  private
    def cached_quotes(on, currency)
      found = {}
      (0..7).each do |offset|
        quotes = @cache.read("zakat/metals/v1/#{currency}/#{(on - offset).iso8601}")
        next unless quotes

        quotes.each do |metal, quote|
          next unless quote.currency == currency && quote.quoted_on.between?(on - 7, on) && quote.price_per_gram.positive?

          found[metal] ||= quote
        end
        break if found.size == 2
      end
      found
    end

    def report_failure(on, currency, code)
      return unless defined?(DebugLogEntry)

      DebugLogEntry.capture(category: "zakat", level: "warn", message: "Metal prices could not be fully refreshed",
        source: self.class.name, provider_key: "metalprice_api",
        metadata: { requested_on: on.iso8601, currency:, failure_code: code })
    end
end
