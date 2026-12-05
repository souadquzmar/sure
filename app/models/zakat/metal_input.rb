class Zakat::MetalInput < ApplicationRecord
  self.table_name = "zakat_metal_inputs"
  self.filter_attributes += %i[grams purity ownership_share resale_value reference name]

  belongs_to :profile, class_name: "Zakat::Profile", foreign_key: :zakat_profile_id, inverse_of: :metal_inputs
  belongs_to :account, optional: true
  validates :account_id, uniqueness: { scope: :zakat_profile_id }, allow_nil: true
  validates :name, presence: true, length: { maximum: 100 }
  validates :metal, inclusion: { in: %w[gold silver] }
  validates :reference, length: { maximum: 255 }

  validate do
    Zakat::Contract.validate_as_of(self)
    Zakat::Contract.validate_currency(self, :currency)
    errors.add(:profile, :invalid) if Current.user && profile&.user != Current.user
    Zakat::Contract.validate_account_access(self) if account_id
    errors.add(:account, :invalid) if account && account.accountable_type != "OtherAsset"
    if disposed_on_before_type_cast.present?
      date = Zakat::Contract.date(disposed_on_before_type_cast)
      errors.add(:disposed_on, :invalid) unless date && as_of && date.between?(as_of, Date.current)
    end
    Zakat::Contract.validate_decimal(self, :ownership_share, precision: 9, scale: 8, max: Zakat::Contract::ONE)
    errors.add(:ownership_share, :blank) if ownership_share.nil?
    Zakat::Contract.validate_decimal(self, :grams, precision: 19, scale: 6, positive: true)
    Zakat::Contract.validate_decimal(self, :purity, precision: 9, scale: 8, max: Zakat::Contract::ONE, positive: true)
    Zakat::Contract.validate_decimal(self, :resale_value, precision: 19, scale: 4)
    errors.add(:reference, :blank) if resale_value && reference.blank?
    errors.add(:grams, :blank) unless resale_value || (grams && purity)
  end
end
