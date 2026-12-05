class Zakat::InputWriter
  class StaleRevision < StandardError; end
  class Forbidden < StandardError; end

  DATE_FIELDS = %i[currency capacity_status hawl_start_on lunar_anniversary_on continuity_status inventory_complete
    no_other_qualifying_debts gold_price_per_gram gold_quote_on gold_quote_currency gold_quote_source
    silver_price_per_gram silver_quote_on silver_quote_currency silver_quote_source].freeze
  ASSET_FIELDS = %i[purpose ownership_status ownership_share entrusted_amount prohibited_remaining_amount
    other_approved_exclusion_amount classification component_key valuation applies_forward].freeze
  DEBT_FIELDS = %i[ownership_share remaining_attributable_principal eligible_principal evidence_reference].freeze

  def initialize(user:, as_of:, revision:, observed_at: Time.current, policy: Zakat::Policy.current)
    @user = user
    @as_of = as_of
    @revision = revision.to_s
    @observed_at = observed_at
    @policy = policy
  end

  def save_date(attributes)
    attributes = checked_attributes(attributes, DATE_FIELDS)
    write do |profile|
      policy = @policy
      input = profile.date_inputs.find_or_initialize_by(as_of: @as_of)
      if policy && [ input.policy_id, input.rule_version ] != [ policy.id, policy.version ] && !attributes.key?(:inventory_complete)
        attributes[:inventory_complete] = nil
      end
      input.update!(attributes.merge(confirmed_at: @observed_at, policy_id: policy&.id, rule_version: policy&.version))
      profile.reporting_currency = input.currency if @as_of == Date.current || profile.reporting_currency.nil?
      profile.setup_step = [ profile.setup_step, 1 ].max if policy == Zakat::Policy.practical
    end
  end

  def save_asset(account_id, attributes)
    account = authorized_account(account_id)
    attributes = checked_attributes(attributes, ASSET_FIELDS)
    component = attributes.delete(:component_key) || Zakat::AssetInput.component_for(account)
    raise ActiveRecord::RecordNotFound unless component

    share = case attributes[:ownership_status]
    when "confirmed" then Zakat::Contract::ONE
    when "third_party" then Zakat::Contract::ZERO
    else attributes[:ownership_share]
    end
    write do |profile|
      input = profile.asset_inputs.find_or_initialize_by(account: account, component_key: component, as_of: @as_of)
      input.update!(attributes.merge(currency: account.currency, confirmed_at: @observed_at, ownership_share: share,
        classification: attributes[:classification] || Zakat::Contract::PURPOSE_CLASSIFICATIONS.fetch(attributes[:purpose], "unknown")))
    end
  end

  def save_debt(account_id, attributes)
    account = authorized_account(account_id)
    raise ActiveRecord::RecordNotFound unless account.liability? && Zakat::Contract::LIABILITY_TYPES.include?(account.accountable_type)

    attributes = checked_attributes(attributes, DEBT_FIELDS)
    write do |profile|
      policy = @policy
      policy = nil unless policy&.debt_treatment == :confirmed_principal
      input = profile.debt_inputs.find_or_initialize_by(account: account, as_of: @as_of)
      input.update!(attributes.merge(currency: account.currency, confirmed_at: @observed_at,
        policy_id: policy&.id, rule_version: policy&.version))
      profile.setup_step = [ profile.setup_step, 4 ].max if policy == Zakat::Policy.practical
    end
  end

  def save_assets(rows)
    raise ArgumentError unless rows.is_a?(Hash) && rows.size <= 250

    # One lock and one revision cover the entire review, including access checks.
    write do |profile|
      rows.each do |account_id, components|
        account = authorized_account(account_id)
        components = [ components ] unless components.is_a?(Array)
        components.each do |attributes|
          values = checked_attributes(attributes, ASSET_FIELDS)
          values[:purpose] ||= {
            "monetary_cash" => "owned_savings", "precious_metal" => "personal_use", "personal_asset" => "personal_use",
            "rental_asset" => "rental", "operating_asset" => "operating", "trade_asset" => "trade",
            "trading_share" => "trade", "long_term_share" => "long_term_income", "fund" => "long_term_income",
            "pension" => "long_term_income", "crypto" => "owned_savings", "receivable" => "owned_savings"
          }.fetch(values[:classification], "unknown")
          component = values.delete(:component_key) || Zakat::AssetInput.component_for(account)
          raise ActiveRecord::RecordNotFound unless component

          share = case values[:ownership_status]
          when "confirmed" then Zakat::Contract::ONE
          when "third_party" then Zakat::Contract::ZERO
          else values[:ownership_share]
          end
          input = profile.asset_inputs.find_or_initialize_by(account:, component_key: component, as_of: @as_of)
          exclusions = input.new_record? ? Zakat::Contract::EXCLUSIONS.values.index_with { Zakat::Contract::ZERO } : {}
          input.update!(exclusions.merge(values).merge(currency: account.currency, ownership_share: share, confirmed_at: @observed_at,
            classification: values[:classification] || Zakat::Contract::PURPOSE_CLASSIFICATIONS.fetch(values[:purpose], "unknown")))
        end
      end
      profile.setup_step = [ profile.setup_step, 2 ].max
    end
  end

  def save_metal(id, attributes)
    fields = %i[name metal grams purity ownership_share currency resale_value reference account_id disposed_on]
    values = checked_attributes(attributes, fields)
    authorized_account(values[:account_id]) if values[:account_id]
    write do |profile|
      input = id.present? ? profile.metal_inputs.find(id) : profile.metal_inputs.new
      input.update!(values.merge(as_of: @as_of, confirmed_at: @observed_at))
      profile.setup_step = [ profile.setup_step, 3 ].max
    end
  end

  def delete_metal(id)
    write { |profile| profile.metal_inputs.find(id).destroy! }
  end

  def save_progress(step)
    raise ArgumentError unless step.to_s.match?(/\A[0-6]\z/)

    write { |profile| profile.setup_step = [ profile.setup_step, step.to_i ].max }
  end

  def save_hawl(attributes, confirm_start: false)
    values = checked_attributes(attributes, DATE_FIELDS)
    start = Zakat::Contract.date(values[:hawl_start_on])
    values[:lunar_anniversary_on] ||= Zakat::LunarCalendar.anniversary(start) if start
    write do |profile|
      input = profile.date_inputs.find_or_initialize_by(as_of: @as_of)
      input.update!(values.merge(confirmed_at: @observed_at, policy_id: @policy.id, rule_version: @policy.version))
      if confirm_start && start && start != @as_of
        starting = profile.date_inputs.find_or_initialize_by(as_of: start)
        starting.update!(values.slice(:currency, :capacity_status, :inventory_complete, :no_other_qualifying_debts)
          .merge(confirmed_at: @observed_at, policy_id: @policy.id, rule_version: @policy.version))
      end
      profile.setup_step = [ profile.setup_step, 5 ].max
    end
  end

  private
    def authorize_user!
      raise Forbidden unless @user && !@user.guest? && (!Current.user || Current.user == @user)
    end

    def authorized_account(id)
      authorize_user!
      @user.accessible_accounts.historical.find(id)
    end

    def checked_attributes(attributes, fields)
      attributes = attributes.to_h.symbolize_keys
      raise ArgumentError unless (attributes.keys - fields).empty?

      attributes = attributes.transform_values { |value| value == "" ? nil : value }
      if attributes[:valuation].is_a?(Hash)
        bools = %w[ratio_estimated accessible collectible retirement common_crypto use_account_value]
        attributes[:valuation] = attributes[:valuation].stringify_keys.transform_values { |value| value == "" ? nil : value }.compact
        attributes[:valuation].each do |key, value|
          attributes[:valuation][key] = ActiveModel::Type::Boolean.new.cast(value) if bools.include?(key)
        end
      end
      attributes
    end

    def write
      authorize_user!
      raise ArgumentError unless @as_of.is_a?(Date) && @as_of <= Date.current

      Zakat::Profile.transaction do
        profile = Zakat::Profile.find_or_create_by!(user: @user)
        profile.lock!
        raise StaleRevision unless @revision == profile.input_revision.to_s

        yield profile
        profile.input_revision += 1
        profile.save!
      end
    end
end
