# frozen_string_literal: true

class Zakat::Policy
  RATE = BigDecimal("0.025")
  SILVER_NISAB_GRAMS = BigDecimal("595")

  Pack = Data.define(:id, :version, :approval_reference, :madhhab, :monetary_group, :debt_treatment,
    :essential_needs, :nisab_basis, :weights, :calendar, :rate, :rounding, :freshness_days) do
    def supported?
      id.to_s != "" && version.to_s != "" && approval_reference.to_s != "" && madhhab == :hanafi &&
        (monetary_group == :owned_cash || (id == "hanafi-practical-v2" && monetary_group == :qualifying_wealth)) &&
        %i[no_debts confirmed_principal].include?(debt_treatment) &&
        essential_needs == :no_additional_deduction && required_metals && required_metals.all? { |metal| valid_weight?(metal) } &&
        calendar == :confirmed_lunar_dates && rate == Zakat::Policy::RATE &&
        %i[half_up half_even].include?(rounding) && freshness_days == 0
    end

    def required_metals
      case nisab_basis
      when :gold, :silver then [ nisab_basis ]
      when :lower_of_both then %i[gold silver]
      end
    end

    private
      def valid_weight?(metal)
        weight = Zakat::Contract.decimal(weights&.fetch(metal, nil))
        weight&.positive?
      end
  end

  APPROVED = [
    Pack.new(id: "hanafi-monetary-v1", version: "1",
      approval_reference: "docs/zakat/to-be/DECISIONS.md#hanafi-monetary-v1-team-approval",
      madhhab: :hanafi, monetary_group: :owned_cash, debt_treatment: :no_debts,
      essential_needs: :no_additional_deduction, nisab_basis: :silver,
      weights: { silver: SILVER_NISAB_GRAMS }.freeze, calendar: :confirmed_lunar_dates,
      rate: RATE, rounding: :half_up, freshness_days: 0)
  ].freeze

  def self.current
    APPROVED.first
  end

  # The legacy writer keeps its v1 default; the guided setup opts into v2.
  PRACTICAL = APPROVED.first.with(id: "hanafi-practical-v2", version: "2",
    approval_reference: "docs/zakat/policies/hanafi-practical-v2.md", monetary_group: :qualifying_wealth,
    debt_treatment: :confirmed_principal).freeze

  def self.practical
    PRACTICAL
  end

  def self.resolve(id, version)
    (APPROVED + [ PRACTICAL ]).find { |pack| pack.id == id && pack.version == version && pack.supported? }
  end
end
