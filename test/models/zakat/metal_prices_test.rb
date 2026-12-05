require_relative "../../support/zakat_unit_helper"
require "faraday"
require "faraday/retry"
unless defined?(Rails) && Rails.respond_to?(:application)
  require_relative "../../../app/models/provider"
  require_relative "../../../app/models/provider/metalprice_api"
  require_relative "../../../app/models/zakat/metal_prices"
end

class Zakat::MetalPricesTest < Minitest::Test
  def setup
    @date = Date.new(2026, 12, 1)
    @cache = ActiveSupport::Cache::MemoryStore.new
    @url = "https://api.metalpriceapi.com/v1/2026-12-01?base=USD&currencies=XAU,XAG"
  end

  def book
    Zakat::MetalPrices.new(cache: @cache, provider: Provider::MetalpriceApi.new(api_key: "test-key", max_retries: 0))
  end

  def response(date = @date)
    { success: true, base: "USD", timestamp: Time.utc(date.year, date.month, date.day, 12).to_i,
      rates: { XAU: 0.0005, XAG: 0.04, USDXAU: 2000, USDXAG: 25 } }
  end

  def test_reciprocal_troy_ounce_rates_are_normalized_to_currency_per_gram_and_cached
    request = stub_request(:get, @url).with(headers: { "X-API-KEY" => "test-key" })
      .to_return(body: response.to_json)
    quotes = book.fetch(on: @date, currency: "USD")
    assert_includes quotes.keys, :gold
    assert_in_delta 64.3014931373, quotes.fetch(:gold).price_per_gram, 0.00000001
    assert_in_delta 0.8037686642, quotes.fetch(:silver).price_per_gram, 0.00000001
    assert_equal @date, quotes.fetch(:silver).quoted_on
    assert_equal "MetalpriceAPI", quotes.fetch(:silver).source
    assert_equal quotes, book.fetch(on: @date, currency: "USD")
    assert_requested request, times: 1
  end

  def test_live_quotes_keep_the_actual_preceding_market_date
    stub_request(:get, "https://api.metalpriceapi.com/v1/latest?base=USD&currencies=XAU,XAG")
      .to_return(body: response(Date.current - 1).to_json)

    quotes = book.fetch(on: Date.current, currency: "USD")
    assert_includes quotes.keys, :gold
    assert_equal Date.current - 1, quotes.fetch(:gold).quoted_on
  end

  def test_timeout_uses_a_preceding_cached_quote_without_future_leakage
    stub_request(:get, @url).to_return(body: response.to_json)
    book.fetch(on: @date, currency: "USD")
    stub_request(:get, "https://api.metalpriceapi.com/v1/2026-12-02?base=USD&currencies=XAU,XAG").to_timeout

    quotes = book.fetch(on: @date + 1, currency: "USD")
    assert_includes quotes.keys, :silver
    quote = quotes.fetch(:silver)
    assert_equal @date, quote.quoted_on
    assert quote.estimated?(@date + 1)
    assert_empty book.fetch(on: @date - 1, currency: "USD", cached_only: true)
  end

  def test_future_prices_and_invalid_or_zero_rates_are_rejected
    stub_request(:get, @url).to_return(body: response(@date + 1).to_json)
    assert_empty book.fetch(on: @date, currency: "USD")
    @cache.clear
    stub_request(:get, @url).to_return(body: response.merge(rates: { XAU: "0", XAG: "NaN" }).to_json)
    assert_empty book.fetch(on: @date, currency: "USD")
  end

  def test_rate_limits_are_cooled_down_and_never_retried_by_page_navigation
    request = stub_request(:get, @url).to_return(status: 429, body: "rate limited")
    assert_empty book.fetch(on: @date, currency: "USD")
    assert_empty book.fetch(on: @date, currency: "USD")
    assert_requested request, times: 1
  end

  def test_missing_credentials_return_known_cached_quotes_without_network_calls
    prices = Zakat::MetalPrices.new(cache: @cache, provider: Provider::MetalpriceApi.new(api_key: nil))
    assert_empty prices.fetch(on: @date, currency: "USD")
    assert_not_requested :get, /metalpriceapi/
  end

  def test_a_missing_gold_quote_does_not_discard_a_valid_silver_nisab_price
    stub_request(:get, @url).to_return(body: response.merge(rates: { XAG: "0.04" }).to_json)
    quotes = book.fetch(on: @date, currency: "USD")

    assert_includes quotes.keys, :silver
    assert_in_delta 0.8037686642, quotes.fetch(:silver).price_per_gram, 0.00000001
    refute_includes quotes.keys, :gold
  end

  def test_transient_timeout_retries_are_bounded
    request = stub_request(:get, @url).to_timeout.then.to_return(body: response.to_json)
    prices = Zakat::MetalPrices.new(cache: @cache, provider: Provider::MetalpriceApi.new(api_key: "test-key", max_retries: 1))
    assert_includes prices.fetch(on: @date, currency: "USD").keys, :silver
    assert_requested request, times: 2
  end

  def test_partial_refresh_preserves_the_other_metal_with_its_original_quote_date
    stub_request(:get, @url).to_return(body: response.to_json)
    book.fetch(on: @date, currency: "USD")
    stub_request(:get, "https://api.metalpriceapi.com/v1/2026-12-02?base=USD&currencies=XAU,XAG")
      .to_return(body: response(@date + 1).merge(rates: { XAU: "0.00045" }).to_json)

    quotes = book.fetch(on: @date + 1, currency: "USD")

    assert_equal @date + 1, quotes.fetch(:gold).quoted_on
    assert_equal @date, quotes[:silver]&.quoted_on
  end
end
