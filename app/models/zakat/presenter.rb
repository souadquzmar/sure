require "ostruct"

class Zakat::Presenter
  attr_reader :input, :result

  def initialize(user:, input:, result:)
    @input = input
    @result = result
    @user = user
    @profile = Zakat::Profile.find_by(user: user)
    @accounts = user.accessible_accounts.historical.order(:name, :id).index_by(&:id)
    @asset_inputs = metadata(@profile&.asset_inputs)
    @debt_inputs = metadata(@profile&.debt_inputs)
    @metals = @profile ? @profile.metal_inputs.where(account_id: [ nil, *@accounts.keys ]).index_by { |metal| "metal:#{metal.id}" } : {}
  end

  def changed?
    return true unless input.sync_state.coherent && input.input_revision == (@profile&.input_revision || 0)

    ids = input.sync_state.authorized_accounts.map(&:authorized_source_key).to_set
    current_ids = Account.uncached { @user.accessible_accounts.historical.pluck(:id).to_set }
    ids != @accounts.keys.to_set || ids != current_ids
  end

  def settings_confirmed?
    @profile&.date_inputs&.exists?(as_of: input.requested_date, confirmed_at: ..input.observed_at)
  end

  def rows
    result.breakdown
  end

  def account_name(row)
    @metals[row.source_key]&.name || @accounts.fetch(row.source_key).name
  end

  def reviewable_accounts
    @accounts.values.select { |account| Zakat::AssetInput.component_for(account) || debt?(account) }
  end

  def debt?(account)
    account.liability? && Zakat::Contract::LIABILITY_TYPES.include?(account.accountable_type)
  end

  def annotation(account)
    if debt?(account)
      @debt_inputs[account.id] || Zakat::DebtInput.new
    else
      @asset_inputs[account.id] || Zakat::AssetInput.new
    end
  end

  def purposes(account)
    case account.accountable_type
    when "Depository", "Investment" then %w[unknown owned_savings]
    when "Property", "Vehicle", "OtherAsset" then %w[unknown personal_use rental operating trade]
    else %w[unknown]
    end
  end

  def provisional_nisab(date)
    return if input.policy

    quote = input.threshold_facts.find { |fact| fact.as_of == date }&.quotes&.find { |entry| entry.metal == :silver }
    quote&.normalized_price_per_gram&.*(Zakat::Policy::SILVER_NISAB_GRAMS)
  end

  def threshold_amounts
    group = result.groups.first
    [ group.start_nisab || provisional_nisab(group.start_date), group.end_nisab || provisional_nisab(group.end_date) ]
  end

  def format_money(amount, currency = result.currency)
    return I18n.t("zakat.experience.add_details") if amount.nil? || !Zakat::Contract.currency?(currency)

    money = Money.new(amount, currency)
    return money.format(precision: [ amount.scale, money.currency.default_precision ].max) unless input.policy

    precision = money.currency.default_precision
    rounded = amount.round(precision, input.policy.rounding)
    Money.new(rounded, currency).format(precision: precision)
  end

  def onboarding?
    !@profile || @profile.setup_step < 6
  end

  def resume_step
    %w[preferences assets metals debts hawl review][[ @profile&.setup_step || 0, 5 ].min]
  end

  def setup_action
    return :resolve unless onboarding?

    resume_step == "preferences" ? :get_started : :continue_setup
  end

  def categories
    rows.select { |row| row.treatment == :included && row.component_key != "debt" }.group_by do |row|
      category_for(row)
    end
  end

  def category_total(rows)
    rows.filter_map(&:included_amount).sum(Zakat::Contract::ZERO)
  end

  def excluded_rows
    rows.select { |row| row.treatment == :excluded }
  end

  def review_rows
    rows.select { |row| row.treatment == :review }
  end

  def debt_rows
    rows.select { |row| row.component_key == "debt" && row.treatment == :included }
  end

  def assumption_keys
    codes = result.reason_codes
    keys = []
    keys << :ownership if codes.include?(:ownership_assumed)
    keys << :partial_inventory if review_rows.any? || input.eligibility.inventory_complete == false
    keys << :debts if review_rows.any? { |row| row.component_key == "debt" } || !input.liability_inventory_confirmed
    keys << :history if codes.intersect?(%i[hawl_unknown capacity_unknown historical_coverage_missing])
    keys << :pricing if codes.include?(:threshold_missing)
    keys << :dates if codes.intersect?(%i[balance_estimated source_estimated fx_estimated price_estimated])
    keys << :principal if codes.include?(:principal_window_estimated)
    keys << :metals if codes.include?(:metal_estimated)
    keys << :ratios if codes.include?(:ratio_estimated)
    keys << :policy if codes.include?(:policy_unapproved)
    keys
  end

  def completion_tasks
    keys = assumption_keys
    review_steps = review_rows.map { |row| review_step(row) }
    tasks = []
    tasks << :assets if review_steps.include?("assets") || keys.intersect?(%i[ownership ratios]) || input.eligibility.inventory_complete == false
    tasks << :metals if review_steps.include?("metals") || keys.include?(:metals)
    tasks << :debts if keys.intersect?(%i[debts principal])
    tasks << :hawl if keys.include?(:history)
    tasks << :pricing if keys.include?(:pricing)
    tasks << :policy if keys.include?(:policy)
    tasks
  end

  def quotes
    fact = input.threshold_facts.find { |entry| entry.as_of == result.assessment_date }
    fact ? fact.quotes.select { |quote| quote.data_state == :usable } : []
  end

  def pricing_configured?
    Provider::MetalpriceApi.new.configured?
  end

  def projection?
    result.result_kind.in?(%i[annual_projection hawl_in_progress])
  end

  def financial_updated_at
    input.items.filter_map(&:source_updated_at).max
  end

  def source_date(row)
    item = input.items.find { |entry| entry.source_key == row.source_key && entry.component_key == row.component_key }
    item&.source_observed_on || row.evidence.find { |fact| fact.kind.in?(%i[ledger account_observation]) }&.effective_on
  end

  def financial_classification(row)
    return I18n.t("zakat.components.debt") if row.component_key == "debt"

    I18n.t("zakat.experience.classifications.#{row.classification}", default: :"zakat.experience.classifications.unknown")
  end

  def review_step(row)
    return "debts" if row.component_key == "debt"
    return "metals" if @metals.key?(row.source_key)

    "assets"
  end

  def setup_rows
    annotations = @profile ? @profile.asset_inputs.where(account_id: @accounts.keys, as_of: ..input.assessment_date)
      .where("as_of = ? OR applies_forward = TRUE", input.assessment_date).order(:as_of).group_by { |entry| [ entry.account_id, entry.component_key ] } : {}
    @accounts.values.select(&:asset?).flat_map do |account|
      components = [ Zakat::AssetInput.component_for(account) ]
      components << "holdings" if account.accountable_type == "Investment"
      components.map do |component|
        annotation = annotations[[ account.id, component ]]&.last
        annotation ||= Zakat::AssetInput.new(component_key: component, classification: suggested_classification(account, component),
          ownership_status: account.owner_id == @user.id ? "confirmed" : "unknown", applies_forward: true,
          entrusted_amount: 0, prohibited_remaining_amount: 0, other_approved_exclusion_amount: 0)
        { account:, component:, annotation:, key: "#{account.id}:#{component}" }
      end
    end
  end

  def classification_choices
    %w[unknown monetary_cash precious_metal personal_asset rental_asset operating_asset trade_asset trading_share long_term_share fund pension crypto receivable]
      .map { |value| [ I18n.t("zakat.experience.classifications.#{value}"), value ] }
  end

  def valuation_for(row)
    input.items.find { |item| item.source_key == row.source_key && item.component_key == row.component_key }&.valuation || {}
  end

  def valuation_fields(annotation)
    OpenStruct.new(annotation.valuation)
  end

  def qualifying_percentage(row)
    value = Zakat::Contract.decimal(valuation_for(row)[:qualifying_ratio])
    value * 100 if value
  end

  def monthly_chart_max(points)
    [ points.filter_map { |point| point.result.estimated_amount }.max || 1, 1 ].max
  end

  def metal_inputs
    @metals.values
  end

  def metal_account_choices
    [ [ I18n.t("zakat.experience.no_existing_account"), "" ] ] +
      @accounts.values.select { |account| account.accountable_type == "OtherAsset" }.map { |account| [ account.name, account.id ] }
  end

  def next_date
    input.eligibility.lunar_anniversary
  end

  private
    def category_for(row)
      return :cash if row.component_key == "cash"

      case row.classification
      when "precious_metal" then :metals
      when "trading_share", "long_term_share", "fund", "pension" then :investments
      when "crypto" then :crypto
      when "trade_asset" then :trade
      else :other
      end
    end

    def suggested_classification(account, component)
      return "monetary_cash" if component == "cash"
      return "precious_metal" if account.name.match?(/gold|silver|jewel|bullion|ذهب|فضة/i)
      return "crypto" if account.accountable_type == "Crypto"

      "unknown"
    end

    def metadata(relation)
      return {} unless relation

      relation.where(as_of: input.assessment_date, account_id: @accounts.keys).index_by(&:account_id)
    end
end
