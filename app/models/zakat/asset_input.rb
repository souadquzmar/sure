class Zakat::AssetInput < ApplicationRecord
  self.table_name = "zakat_asset_inputs"
  self.filter_attributes += %i[ownership_share entrusted_amount prohibited_remaining_amount other_approved_exclusion_amount valuation]

  belongs_to :profile, class_name: "Zakat::Profile", foreign_key: :zakat_profile_id, inverse_of: :asset_inputs
  belongs_to :account

  validates :as_of, uniqueness: { scope: %i[zakat_profile_id account_id component_key] }
  validates :component_key, inclusion: { in: %w[cash asset_value holdings] }
  validates :classification, inclusion: { in: Zakat::Contract::CLASSIFICATIONS }
  validates :purpose, inclusion: { in: Zakat::Contract::PURPOSES }
  validates :ownership_status, inclusion: { in: Zakat::Contract::OWNERSHIP }

  validate do
    Zakat::Contract.validate_as_of(self)
    Zakat::Contract.validate_account_access(self)
    Zakat::Contract.validate_currency(self, :currency)
    Zakat::Contract.validate_decimal(self, :ownership_share, precision: 9, scale: 8, max: Zakat::Contract::ONE)
    Zakat::Contract::EXCLUSIONS.each_value do |attribute|
      Zakat::Contract.validate_decimal(self, attribute, precision: 19, scale: 4)
    end
    validate_component unless errors.include?(:account)
    validate_share
    validate_exclusions if errors.empty?
    validate_valuation
  end

  def self.component_for(account)
    %w[Depository Investment].include?(account.accountable_type) ? "cash" : "asset_value" if account.asset?
  end

  private
    def validate_component
      components = [ self.class.component_for(account) ]
      components << "holdings" if account.accountable_type == "Investment"
      errors.add(:component_key, :invalid) unless account && components.include?(component_key)
      return if purpose == "unknown"

      practical_purposes = {
        "precious_metal" => %w[personal_use owned_savings], "crypto" => %w[owned_savings trade],
        "trading_share" => %w[trade], "long_term_share" => %w[long_term_income],
        "fund" => %w[long_term_income], "pension" => %w[long_term_income], "receivable" => %w[owned_savings]
      }
      if practical_purposes.key?(classification)
        errors.add(:purpose, :invalid) unless practical_purposes[classification].include?(purpose)
        sources = case classification
        when "trading_share", "long_term_share", "fund", "pension" then [ "Investment" ]
        when "crypto" then [ "Crypto" ]
        else [ "OtherAsset" ]
        end
        errors.add(:classification, :invalid) unless sources.include?(account.accountable_type)
        if sources == [ "Investment" ]
          errors.add(:component_key, :invalid) unless component_key == "holdings"
        end
        return
      end

      valid = Zakat::Contract::PURPOSE_CLASSIFICATIONS[purpose] == classification
      valid &&= (purpose == "owned_savings") == (component_key == "cash")
      errors.add(:purpose, :invalid) unless valid
    end

    def validate_valuation
      allowed = %w[metal grams purity method reference qualifying_ratio ratio_source ratio_estimated accessible collectible retirement common_crypto use_account_value]
      unless valuation.is_a?(Hash) && (valuation.keys - allowed).empty? && valuation.values.all? { |value| value.is_a?(String) || value == true || value == false }
        errors.add(:valuation, :invalid)
        return
      end
      %w[grams purity qualifying_ratio].each do |key|
        next if valuation[key].blank?

        value = Zakat::Contract.decimal(valuation[key])
        valid = value && value >= 0 && (key == "grams" || value <= 1)
        errors.add(:valuation, :invalid) unless valid
      end
      errors.add(:valuation, :invalid) if valuation.values.any? { |value| value.is_a?(String) && value.length > 255 }
    end

    def validate_share
      share = Zakat::Contract.decimal(read_attribute_before_type_cast(:ownership_share))
      valid = case ownership_status
      when "confirmed" then share == 1
      when "third_party" then share == 0
      when "joint_confirmed" then share && share.positive? && share < 1
      when "unknown" then share.nil?
      end
      errors.add(:ownership_share, :invalid) unless valid
    end

    def validate_exclusions
      amounts = Zakat::Contract::EXCLUSIONS.values.filter_map { |attribute| public_send(attribute) }
      return unless amounts.any?(&:positive?)

      balance = account.balances.find_by(date: as_of, currency: account.currency)
      source = balance&.end_cash_balance if component_key == "cash"
      valid = source && currency == balance.currency && ownership_share && amounts.sum <= source * ownership_share
      errors.add(:base, :invalid) unless valid
    end
end
