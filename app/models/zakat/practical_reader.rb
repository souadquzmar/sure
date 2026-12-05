class Zakat::PracticalReader < Zakat::AssessmentReader
  def initialize(prices: Zakat::MetalPrices.new, cached_prices_only: false, reporting_currency: nil, **attributes)
    super(**attributes)
    @prices = prices
    @cached_prices_only = cached_prices_only
    @reporting_currency = reporting_currency
  end

  private
    def effective_assessment_date(settings)
      @requested_date
    end

    def currency_for(settings)
      @reporting_currency || settings&.currency || @profile&.reporting_currency || @user.family.currency
    end

    def fingerprint_balances(dates)
      Balance.where(account_id: @ids, date: (dates.min - 31)..dates.max)
    end

    def fingerprint_rates(dates)
      ExchangeRate.where(date: (dates.min - 7)..dates.max, to_currency: @currency)
    end

    def policy_for(input)
      # Unversioned legacy confirmations still need an explicit policy review.
      Zakat::Policy.practical unless input && input.policy_id.blank?
    end

    def fx_reader(dates)
      Zakat::FxReader.new(dates:, target: @currency, allow_preceding: true)
    end

    def prepare_sources(dates)
      ActiveRecord::Associations::Preloader.new(records: @accounts, associations: :accountable).call
      @native_balances = Balance.where(account_id: @ids, currency: @accounts.map(&:currency).uniq,
        date: (dates.min - 31)..dates.max).order(:date).group_by(&:account_id)
      @all_assets = @profile ? @profile.asset_inputs.where(account_id: @ids, as_of: ..dates.max,
        confirmed_at: ..@observed_at).order(:as_of).group_by { |entry| [ entry.account_id, entry.component_key ] } : {}
      @metal_inputs = @profile ? @profile.metal_inputs.where(as_of: ..dates.max, confirmed_at: ..@observed_at)
        .where(account_id: [ nil, *@ids ]).to_a : []
      @quotes = {}
      @dated_quotes = {}
      @last_source_changes = dates.index_with do |date|
        Entry.where(account_id: @ids, date: ..date).excluding_pending.excluding_split_parents.group(:account_id).maximum(:updated_at)
      end
      crypto_ids = @accounts.select { |account| account.accountable_type == "Crypto" }.map(&:id)
      @crypto_symbols = Holding.where(account_id: crypto_ids, date: dates).joins(:security)
        .pluck(:account_id, :date, "securities.ticker").group_by { |account_id, date, _| [ account_id, date ] }
    end

    def snapshot(date, settings)
      items, debts = [], []
      @accounts.each do |account|
        next if @metal_inputs.any? { |metal| metal.account_id == account.id && metal_active?(metal, date) }

        balance = Zakat::BalanceObservation.new.call(account:, on: date, balances: @native_balances.fetch(account.id, []))
        issues = practical_issues(account, balance, date)
        if account.liability?
          debts << practical_debt(account, date, balance, issues)
          next
        end
        component = Zakat::AssetInput.component_for(account)
        annotation = asset_annotation(account, component, date)
        items << practical_item(account, date, balance, component, issues, annotation, settings)
        if account.accountable_type == "Investment" && @quality.holding_exposure?(account, balance, date)
          holdings_annotation = asset_annotation(account, "holdings", date)
          items << practical_item(account, date, balance, "holdings", issues, holdings_annotation, settings)
        end
      end
      @metal_inputs.each { |metal| items << manual_metal(metal, date, settings) if metal_active?(metal, date) }
      Contract::Endpoint.new(date:, items:, liabilities: debts, liability_inventory_confirmed: settings&.no_other_qualifying_debts,
        threshold_as_of: date, capacity: settings&.capacity_status || "unknown", evidence: confirmation(settings),
        inventory_complete: settings&.inventory_complete)
    end

    def asset_annotation(account, component, date)
      @all_assets.fetch([ account.id, component ], []).select do |annotation|
        annotation.as_of == date || (annotation.applies_forward? && annotation.as_of < date)
      end.last
    end

    def practical_issues(account, balance, date)
      issues = @quality.balance_issues(account, balance, date)
      if balance && account.active? && issues.intersection(%i[sync_pending sync_failed sync_stale upstream_fx_gap]).empty?
        issues = [ :source_estimated ] if issues.any?
        issues += [ :balance_estimated ] if balance.date != date
        issues += [ :source_estimated ] if balance.respond_to?(:source) && balance.source == :current_account
        # A preceding observation is usable only while no later ledger changes
        # are waiting to be incorporated. Native synchronization owns replay.
        changed = @last_source_changes.fetch(date)[account.id]&.>(balance.updated_at)
        issues = [ :sync_stale ] if changed
      end
      issues
    end

    def practical_item(account, date, balance, component, issues, annotation, settings)
      warnings = issues.intersection(Zakat::PracticalEngine::ESTIMATION_REASONS)
      row = item(account, date, balance, component, issues - warnings, annotation).with(source_observed_on: balance&.date)
      details = annotation&.valuation&.symbolize_keys || {}
      if row.fx.validation == :valid && row.fx.quoted_on != date
        warnings << :fx_estimated
      end
      if annotation && annotation.as_of != date && annotation.applies_forward?
        details[:ratio_estimated] = true if details[:qualifying_ratio].present?
        row = row.with(evidence: row.evidence + [ Contract::Evidence.new(kind: :user_confirmation,
          source_key: @user.id, effective_on: date, observed_at: annotation.confirmed_at,
          reference: "Continuing ownership and purpose confirmed from #{annotation.as_of.iso8601}") ])
      end
      if annotation.nil? && component == "cash" && account.owner_id == @user.id
        row = row.with(classification: "monetary_cash", purpose: "owned_savings",
          confirmed_owned_exclusions: zero_exclusions, normalized_owned_exclusions: zero_exclusions)
        details[:ownership_assumed] = true
      end
      if account.accountable_type == "Investment"
        details[:retirement] = retirement?(account)
        details[:accessible] = true unless details[:retirement] || details.key?(:accessible)
        if component == "cash" && !@quality.investment_cash_separable?(account, balance, date)
          # Native provider cash is only safe when the stored cash and holdings
          # reconcile to its total; a linked total alone is never all cash.
          separable = balance && balance.end_cash_balance + balance.end_non_cash_balance == balance.end_balance &&
            (balance.end_non_cash_balance.positive? || !@quality.holding_exposure?(account, balance, date))
          row = row.with(data_state: :needs_review, issues: row.issues + [ :holding_observation_stale ]) unless separable
        end
      end
      if row.classification == "crypto"
        symbols = @crypto_symbols.fetch([ account.id, date ], []).map(&:last)
        details[:common_crypto] = details[:common_crypto] == true ||
          (symbols.present? && symbols.all? { |symbol| %w[BTC ETH SOL USDC USDT].include?(symbol.to_s.upcase) })
      end
      if row.classification == "precious_metal"
        row, details, metal_warnings = value_metal(row, details, date, settings)
        warnings += metal_warnings
      end
      row.with(valuation: details, issues: (row.issues + warnings).uniq)
    end

    def value_metal(row, details, date, settings)
      if details[:use_account_value] == true && details[:reference].present? && row.source_observed_on == date
        return [ row, details.merge(method: "resale"), [] ]
      end

      quote = dated_quotes(date, settings)[details[:metal]&.to_sym]
      valuation = Zakat::MetalValuation.new.call(metal: details[:metal], grams: details[:grams], purity: details[:purity],
        price_per_gram: quote&.normalized_price_per_gram)
      if valuation.amount
        fx = @fx.call(from: @currency, on: date)
        details = details.merge(method: "pure_content", reference: quote.evidence.first.reference, quoted_on: quote.quoted_on.iso8601)
        row = row.with(source_amount: valuation.amount, original_currency: @currency, normalized_amount: valuation.amount,
          source_observed_on: quote.quoted_on, fx:, data_state: :usable, issues: [],
          confirmed_owned_exclusions: zero_exclusions, normalized_owned_exclusions: zero_exclusions)
        [ row, details, [ :metal_estimated ] ]
      else
        [ row.with(data_state: :needs_review, issues: row.issues + [ :metal_details_needed ]), details, [] ]
      end
    end

    def manual_metal(metal, date, settings)
      exact_resale = metal.as_of == date ? metal.resale_value : nil
      quote = dated_quotes(date, settings)[metal.metal.to_sym] unless exact_resale
      valuation = Zakat::MetalValuation.new.call(metal: metal.metal, grams: metal.grams, purity: metal.purity,
        price_per_gram: quote&.normalized_price_per_gram, resale_value: exact_resale, reference: metal.reference)
      currency = exact_resale ? metal.currency : @currency
      fx = @fx.call(from: currency, on: date)
      issues = valuation.amount ? [] : [ :metal_details_needed ]
      issues << :metal_estimated if valuation.state == :estimated
      issues << :fx_missing unless fx.validation == :valid
      issues << :fx_estimated if fx.validation == :valid && fx.quoted_on != date
      evidence = Contract::Evidence.new(kind: :user_confirmation, source_key: metal.id, effective_on: date,
        observed_at: metal.confirmed_at, reference: "Metal inventory confirmed from #{metal.as_of.iso8601}")
      Contract::Item.new(source_key: "metal:#{metal.id}", component_key: "asset_value", source_type: "OtherAsset", as_of: date,
        source_observed_on: exact_resale ? date : quote&.quoted_on, source_updated_at: metal.updated_at,
        source_amount: valuation.amount, original_currency: currency, normalized_amount: @fx.convert(valuation.amount, fx),
        ownership_share: metal.ownership_share,
        ownership_state: metal.ownership_share.zero? ? "third_party" : (metal.ownership_share == 1 ? "confirmed" : "joint_confirmed"),
        confirmed_owned_exclusions: zero_exclusions, normalized_owned_exclusions: zero_exclusions,
        classification: "precious_metal", purpose: "personal_use", fx:, evidence: [ evidence ],
        data_state: valuation.amount && fx.validation == :valid ? :usable : :missing, issues:,
        valuation: { method: exact_resale ? "resale" : "pure_content", metal: metal.metal,
          reference: exact_resale ? metal.reference : quote&.evidence&.first&.reference, name: metal.name,
          grams: metal.grams&.to_s("F"), purity: metal.purity&.to_s("F"), quoted_on: quote&.quoted_on&.iso8601 })
    end

    def practical_debt(account, date, balance, issues)
      debt = liability(account, date, balance, issues - Zakat::PracticalEngine::ESTIMATION_REASONS)
      annotation = @debts[[ account.id, date ]]
      annotation = nil unless annotation&.confirmed_at && annotation.confirmed_at <= @observed_at
      if annotation && annotation.policy_id == Zakat::Policy.practical.id && annotation.evidence_reference.present? &&
          annotation.remaining_attributable_principal && annotation.eligible_principal
        remaining = debt.issues - [ :debt_unverified ]
        debt = debt.with(issues: remaining, data_state: remaining.empty? ? :usable : :needs_review)
      elsif annotation&.ownership_share && account.accountable_type == "Loan" &&
          account.accountable.updated_at.to_date <= date && (issues - Zakat::PracticalEngine::ESTIMATION_REASONS).empty?
        schedule = account.accountable.amortization_schedule
        principal = Zakat::PrincipalWindow.new.call(payments: schedule.payments, on: date,
          outstanding: debt.remaining_principal) if schedule
        if principal
          share = annotation.ownership_share
          evidence = Contract::Evidence.new(kind: :principal_schedule, source_key: account.id, effective_on: date,
            observed_at: account.accountable.updated_at, reference: "Native contractual principal installments within one lunar year")
          debt = debt.with(remaining_attributable_principal: debt.remaining_principal * share,
            confirmed_eligible_amount: principal * share, normalized_eligible_amount: @fx.convert(principal * share, debt.fx),
            policy_id: Zakat::Policy.practical.id, rule_version: Zakat::Policy.practical.version,
            evidence: debt.evidence + [ evidence ], data_state: :usable, issues: [ :principal_window_estimated ])
        end
      end
      debt.with(issues: (debt.issues + issues.intersection(Zakat::PracticalEngine::ESTIMATION_REASONS)).uniq)
    end

    def threshold_fact(date, settings)
      quotes = dated_quotes(date, settings)
      Contract::ThresholdFact.new(as_of: date, basis: :silver, quotes: quotes.values,
        issues: quotes[:silver]&.data_state == :usable ? [] : [ :threshold_missing ])
    end

    def dated_quotes(date, settings)
      @dated_quotes[date] ||= %i[gold silver].filter_map do |metal|
        quote = manual_quote(metal, date, settings)
        quote = normalize_quote(market_quotes(date)[metal], date, :market_quote) unless quote&.data_state == :usable
        [ metal, quote ] if quote
      end.to_h
    end

    def manual_quote(metal, date, settings)
      price = settings&.public_send("#{metal}_price_per_gram")
      quoted_on = settings&.public_send("#{metal}_quote_on")
      source = settings&.public_send("#{metal}_quote_source")
      return unless price&.positive? && source.present? && quoted_on&.between?(date - 7, date)

      currency = settings.public_send("#{metal}_quote_currency")
      quote = Provider::MetalpriceApi::Quote.new(metal:, currency:, price_per_gram: price, quoted_on:, source:)
      normalize_quote(quote, date, :user_confirmation)
    end

    def normalize_quote(quote, date, kind)
      return unless quote

      fx = @fx.call(from: quote.currency, on: date)
      evidence = Contract::Evidence.new(kind:, source_key: quote.metal.to_s, effective_on: quote.quoted_on,
        observed_at: @observed_at, reference: quote.source)
      Contract::MetalQuote.new(metal: quote.metal, price_per_gram: quote.price_per_gram, currency: quote.currency,
        quoted_on: quote.quoted_on, normalized_price_per_gram: @fx.convert(quote.price_per_gram, fx), fx:,
        evidence: [ evidence ], data_state: fx.validation == :valid ? :usable : :missing)
    end

    def market_quotes(date)
      @quotes[date] ||= @prices.fetch(on: date, currency: @currency, cached_only: @cached_prices_only)
    end

    def balance_evidence(balance)
      return super unless balance.respond_to?(:source) && balance.source == :current_account

      [ Contract::Evidence.new(kind: :account_observation, source_key: balance.id, effective_on: balance.date,
        observed_at: balance.updated_at, reference: "accounts.current_balance") ]
    end

    def zero_exclusions
      Contract::EXCLUSIONS.transform_values { Contract::ZERO }
    end

    def metal_active?(metal, date)
      metal.as_of <= date && (!metal.disposed_on || date < metal.disposed_on)
    end

    def retirement?(account)
      account.accountable_type == "Investment" && account.accountable.subtype.to_s.match?(/401|403|457|ira|pension|sipp|rrsp|super|nps|apy|riester|pillar/)
    end
end
