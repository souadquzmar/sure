# The v1 engine remains the strict historical contract. This successor reuses its
# decimal arithmetic, duplicate checks, ownership rules and endpoint eligibility.
class Zakat::PracticalEngine < Zakat::Engine
  ESTIMATION_REASONS = %i[ownership_assumed balance_estimated source_estimated fx_estimated ratio_estimated metal_estimated price_estimated principal_window_estimated].freeze

  def call(input)
    policy = input.policy
    valid_policy = policy&.supported? && [ policy.id, policy.version ] == [ input.policy_id, input.rule_version ]
    policy = nil unless valid_policy
    ending = summarize(input.items, input.liabilities, input.assessment_date, input.currency, policy)
    start = input.history.start_snapshot
    starting = summarize(start.items, start.liabilities, start.date, input.currency, policy) if start
    start_nisab = threshold(input, policy, start.date) if policy && start
    end_nisab = threshold(input, policy, input.assessment_date) if policy
    reasons = review_reasons(input, policy, start, starting, ending, start_nisab, end_nisab)
    complete = reasons.empty?
    known = ending.subtotal && input.sync_state.coherent && policy && input.contract_version == Contract::VERSION &&
      input.assessment_date <= input.requested_date
    status, estimate, decision = eligibility(input, starting, ending, start_nisab, end_nisab, policy) if complete
    reasons << decision if decision
    if known && !complete
      status = end_nisab && ending.net < end_nisab ? :below_nisab : :projected
      estimate = status == :below_nisab ? ZERO : ending.net * policy.rate
      if input.eligibility.capacity == "confirmed_not_eligible"
        status, estimate = :not_eligible, ZERO
      end
    end
    completeness = complete ? :complete : (known ? :partial : :blocked)
    group = Contract::MonetaryGroup.new(group_id: "qualifying_wealth", policy_id: policy&.id, rule_version: policy&.version,
      currency: input.currency, start_date: start&.date, end_date: input.assessment_date,
      gross_eligible: (ending.gross if known), eligible_deductions: (ending.deductions if known),
      net_zakatable: (ending.net if known), start_nisab:, end_nisab:, rate: policy&.rate, estimated_amount: estimate,
      completeness:, eligibility_status: status || :needs_review, reason_codes: reasons.uniq)
    result = Contract::AssessmentResult.new(contract_version: input.contract_version, policy_id: policy&.id,
      rule_version: policy&.version, requested_date: input.requested_date, assessment_date: input.assessment_date,
      currency: input.currency, observed_at: input.observed_at, input_revision: input.input_revision, completeness:,
      eligibility_status: group.eligibility_status,
      result_kind: complete ? (status == :hawl_in_progress ? :hawl_in_progress : :completed_hawl) : :annual_projection,
      payment_status: :not_tracked, supported_subtotal: (ending.subtotal if known), supported_subset_estimate: nil,
      gross_eligible: group.gross_eligible, eligible_deductions: group.eligible_deductions, net_zakatable: group.net_zakatable,
      nisab: end_nisab, rate: policy&.rate, estimated_amount: estimate, confirmed_due_amount: nil,
      anniversary: input.eligibility.lunar_anniversary, coverage: input.history.coverage, groups: [ group ],
      breakdown: ending.rows, warnings: input.warnings, reason_codes: group.reason_codes, sync_state: input.sync_state)
    Contract.freeze_snapshot(result)
  end

  private
    def review_reasons(input, policy, start, starting, ending, start_nisab, end_nisab)
      reasons = super - %i[sync_pending sync_failed sync_stale]
      reasons << :price_estimated if input.threshold_facts.any? { |fact| fact.quotes.any? { |quote| quote.quoted_on != fact.as_of } }
      (reasons + ending.reasons + (starting&.reasons || []) +
        (ending.rows + (starting&.rows || [])).flat_map(&:reason_codes).intersection(ESTIMATION_REASONS)).uniq
    end

    def classify(item, currency)
      return super if item.ownership_state == "third_party"

      details = item.valuation.symbolize_keys
      candidate = item
      assumptions = item.issues.intersection(ESTIMATION_REASONS)
      if details[:ownership_assumed] == true && item.ownership_state == "unknown" && item.ownership_share.nil?
        candidate = candidate.with(ownership_state: "confirmed", ownership_share: ONE,
          evidence: candidate.evidence + [ Contract::Evidence.new(kind: :user_confirmation, source_key: item.source_key,
            effective_on: item.as_of, observed_at: item.source_updated_at, reference: "Conditional ownership assumption") ])
        assumptions += [ :ownership_assumed ]
      end
      ratio = ONE
      if item.component_key == "cash" && %w[Depository Investment].include?(item.source_type)
        return [ :review, nil, [ :accessibility_unknown ] ] if item.source_type == "Investment" && details[:retirement] && details[:accessible] != true
      elsif Zakat::ReasonCodes::PURPOSE_EXCLUSIONS.key?([ item.purpose, item.classification ])
        return super(candidate, currency)
      else
        supported = case item.classification
        when "precious_metal"
          item.source_type == "OtherAsset" && %w[resale pure_content].include?(details[:method]) &&
            %w[gold silver].include?(details[:metal]) && details[:reference].present?
        when "trading_share"
          item.source_type == "Investment" && item.component_key == "holdings" && item.purpose == "trade" && details[:accessible] == true
        when "long_term_share", "fund", "pension"
          ratio = Contract.decimal(details[:qualifying_ratio])
          assumptions += [ :ratio_estimated ] if details[:ratio_estimated] == true
          item.source_type == "Investment" && item.component_key == "holdings" &&
            details[:accessible] == true && ratio&.between?(ZERO, ONE) && details[:ratio_source].present?
        when "crypto"
          item.source_type == "Crypto" && details[:accessible] == true && details[:common_crypto] == true
        when "trade_asset"
          %w[Property Vehicle OtherAsset].include?(item.source_type) && item.purpose == "trade"
        when "receivable"
          item.source_type == "OtherAsset" && details[:collectible] == true && details[:reference].present?
        else
          false
        end
        return [ :review, nil, (item.issues + [ :category_unsupported ]).uniq ] unless supported

        candidate = candidate.with(component_key: "cash", source_type: "Depository", classification: "monetary_cash", purpose: "owned_savings")
      end
      treatment, amount, reasons = super(candidate, currency)
      reasons = [ :qualifying_asset_included ] + (reasons - [ :cash_included ]) if treatment == :included && item.component_key != "cash"
      [ treatment, (amount * ratio if amount), (reasons + assumptions).uniq ]
    end

    def validated_rate(fx, date, from, to)
      return super if fx&.quoted_on == date
      return unless fx&.validation == :valid && fx.kind == :stored && fx.row_id && fx.requested_on == date &&
        fx.from == from && fx.to == to && fx.quoted_on&.between?(date - 7, date)

      rate = Contract.decimal(fx.rate)
      rate if rate&.positive?
    end

    def debt_evidence_valid?(debt)
      super || (debt.evidence.any? { |fact| fact.kind == :principal_schedule && fact.effective_on == debt.as_of && fact.reference.present? } &&
        debt.evidence.any? { |fact| fact.kind == :user_confirmation && fact.effective_on == debt.as_of })
    end

    def deduct(debt, currency, policy)
      treatment, amount, reasons = super
      [ treatment, amount, (reasons + debt.issues.intersection(ESTIMATION_REASONS)).uniq ]
    end

    def threshold(input, policy, date)
      fact = input.threshold_facts.find { |entry| entry.as_of == date && entry.basis == :silver }
      quote = fact&.quotes&.find { |entry| entry.metal == :silver }
      return unless quote && quote.data_state == :usable && quote.quoted_on&.between?(date - 7, date)
      return unless quote.evidence.any? { |entry| entry.reference.present? }

      rate = validated_rate(quote.fx, date, quote.currency, input.currency)
      price = Contract.decimal(quote.price_per_gram)
      return unless rate && price&.positive? && quote.normalized_price_per_gram == price * rate

      quote.normalized_price_per_gram * policy.weights.fetch(:silver)
    end
end
