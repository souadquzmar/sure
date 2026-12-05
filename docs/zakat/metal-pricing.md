# Automatic metal pricing

Set **`METALPRICE_API_KEY`** in the server environment or the installation's existing secret mechanism. Do not place it in browser code or commit it. The provider is a concrete `Provider` subclass using Sure's `Provider::Response` contract; it does not add a new dependency or registry-wide concept.

`Provider::MetalpriceApi` requests `GET /v1/latest` for today and `/v1/YYYY-MM-DD` for historical dates. Authentication uses the `X-API-KEY` header. Only the base currency, fixed public symbols `XAU,XAG` and requested date leave the server. No financial records, account identifiers, weights or ownership facts are sent.

The documented `rates.XAU` and `rates.XAG` values are **troy ounces per base-currency unit**. Normalize using `1 / rate / 31.1034768` to currency per gram. Keep the UTC timestamp's actual quote date. Validate successful status, base currency, positive finite rates and a date no later than requested. [Provider schema, units and authentication](https://metalpriceapi.com/documentation).

Use a subscription that permits the required historical dates and reporting currencies. Plan entitlements, refresh delays and request quotas vary; verify them in the provider account. Do not assume a free key supports every production history/currency combination. This integration uses standard ounce responses and needs no paid grams-unit option. [Current provider plans](https://metalpriceapi.com/pricing).

`Zakat::MetalPrices` caches public quotes locally through `Rails.cache` (Redis where configured), retaining historical quotes up to 400 days. With a null cache store, it uses process-local memory; configure the existing shared Redis cache for durable multi-worker caching. Successful current requests refresh after four hours; historical requests recheck after thirty days. Ordinary failures wait ten minutes before automatic retry; rate limits apply a fifteen-minute provider cooldown. A thirty-second request throttle also covers explicit refresh actions. Provider requests have a two-second connection timeout, four-second response timeout and at most one retry for transient failures, excluding quota responses.

When an exact date is missing, use a cached or returned preceding quote within seven days and expose the actual date. Never use a future quote. If there is no valid quote, keep known financial amounts and conditional projections visible, flag the unresolved Nisab and provide refresh/manual fallback. Failures emit sanitized `DebugLogEntry.capture` metadata with only provider, date, currency and failure code.

Automated provider tests use deterministic WebMock responses and a memory cache. No paid key or live request is needed. Live subscription compatibility remains **UNVERIFIED** until checked in the deployment environment.
