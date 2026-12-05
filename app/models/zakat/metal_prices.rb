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

    key = quote_key(on, currency)
    quotes = cached_quotes(on, currency)
    return quotes if cached_only || !@provider.configured? || @cache.read("zakat/metals/cooldown")
    return quotes if @cache.read("#{key}/checked") && !refresh
    return quotes unless @cache.write("#{key}/requested", true, expires_in: 30.seconds, unless_exist: true)

    # Failures are also cached, so refresh/navigation cannot exhaust the quota.
    @cache.write("#{key}/checked", true, expires_in: 10.minutes)
    response = @provider.fetch_quotes(on:, currency:)
    if response.success?
      fresh = response.data
      actual_key = quote_key(fresh.values.first.quoted_on, currency)
      @cache.write(actual_key, (@cache.read(actual_key) || {}).merge(fresh), expires_in: 400.days)
      quotes = quotes.merge(fresh) { |_, previous, received| previous.quoted_on > received.quoted_on ? previous : received }
      ttl = fresh.size == 2 ? (on == Date.current ? 4.hours : 30.days) : 10.minutes
      @cache.write("#{key}/checked", true, expires_in: ttl)
      report_failure(on, currency, :partial_response) if fresh.size < 2
    else
      @cache.write("zakat/metals/cooldown", true, expires_in: 15.minutes) if response.error.failure_code == :rate_limited
      report_failure(on, currency, response.error.failure_code)
    end
    quotes
  end

  private
    def quote_key(date, currency)
      "zakat/metals/v1/#{currency}/#{date.iso8601}"
    end

    def cached_quotes(on, currency)
      found = {}
      keys = (0..7).map { |offset| quote_key(on - offset, currency) }
      @cache.read_multi(*keys).values_at(*keys).each do |quotes|
        next unless quotes

        quotes.each do |metal, quote|
          next unless quote.currency == currency && quote.quoted_on.between?(on - 7, on) && quote.price_per_gram.positive?

          previous = found[metal]
          found[metal] = quote if !previous || quote.quoted_on > previous.quoted_on
        end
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
