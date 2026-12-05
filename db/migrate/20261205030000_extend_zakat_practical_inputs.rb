class ExtendZakatPracticalInputs < ActiveRecord::Migration[8.1]
  def change
    add_column :zakat_asset_inputs, :valuation, :jsonb, default: {}, null: false
    add_column :zakat_asset_inputs, :applies_forward, :boolean, default: false, null: false
    remove_check_constraint :zakat_asset_inputs, "component_key IN ('cash', 'asset_value')", name: "zakat_asset_inputs_component_key_allowed"
    add_check_constraint :zakat_asset_inputs, "component_key IN ('cash', 'asset_value', 'holdings')", name: "zakat_asset_inputs_component_key_allowed"
    add_column :zakat_profiles, :setup_step, :integer, default: 0, null: false
    add_check_constraint :zakat_profiles, "setup_step BETWEEN 0 AND 6", name: "zakat_profiles_setup_step"

    create_table :zakat_metal_inputs, id: :uuid, default: -> { "gen_random_uuid()" } do |t|
      t.references :zakat_profile, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :account, type: :uuid, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :metal, null: false
      t.date :as_of, null: false
      t.date :disposed_on
      t.decimal :grams, precision: 19, scale: 6
      t.decimal :purity, precision: 9, scale: 8
      t.decimal :ownership_share, precision: 9, scale: 8, null: false
      t.string :currency, null: false
      t.decimal :resale_value, precision: 19, scale: 4
      t.string :reference
      t.datetime :confirmed_at, null: false
      t.timestamps
    end
    add_index :zakat_metal_inputs, %i[zakat_profile_id account_id], unique: true, where: "account_id IS NOT NULL", name: "idx_zakat_metals_profile_account"
    add_check_constraint :zakat_metal_inputs, "metal IN ('gold', 'silver')", name: "zakat_metal_inputs_metal"
    add_check_constraint :zakat_metal_inputs, "disposed_on IS NULL OR disposed_on >= as_of", name: "zakat_metal_inputs_period"
    add_check_constraint :zakat_metal_inputs, "currency ~ '^[A-Z]{3}$'", name: "zakat_metal_inputs_currency"
    %w[grams purity ownership_share resale_value].each do |column|
      bound = %w[purity ownership_share].include?(column) ? " AND #{column} <= 1" : ""
      add_check_constraint :zakat_metal_inputs,
        "#{column} IS NULL OR (#{column}::text NOT IN ('NaN', 'Infinity', '-Infinity') AND #{column} >= 0#{bound})",
        name: "zakat_metal_inputs_#{column}_valid"
    end
  end
end
