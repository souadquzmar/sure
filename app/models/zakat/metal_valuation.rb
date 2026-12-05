class Zakat::MetalValuation
  Result = Data.define(:amount, :state)

  def call(metal:, grams: nil, purity: nil, price_per_gram: nil, resale_value: nil, reference: nil)
    return Result.new(amount: nil, state: :missing) unless %w[gold silver].include?(metal)

    resale = Zakat::Contract.decimal(resale_value)
    return Result.new(amount: resale, state: :verified) if resale && resale >= 0 && reference.present?

    weight = Zakat::Contract.decimal(grams)
    fineness = Zakat::Contract.decimal(purity)
    price = Zakat::Contract.decimal(price_per_gram)
    return Result.new(amount: nil, state: :alloy_review) if fineness && fineness <= BigDecimal("0.5")
    return Result.new(amount: nil, state: :missing) unless weight&.positive? && fineness&.between?(BigDecimal("0.5"), 1) && price&.positive?

    Result.new(amount: weight * fineness * price, state: :estimated)
  end
end
