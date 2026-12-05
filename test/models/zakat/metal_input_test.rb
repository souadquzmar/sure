require "test_helper"
require_relative "../../support/zakat_test_data"

class Zakat::MetalInputTest < ActiveSupport::TestCase
  include ZakatTestData

  test "rejects invalid quantities and disposal dates without creating a private profile" do
    user = users(:empty)
    attributes = { name: "Jewelry", metal: "gold", currency: "USD", ownership_share: "1", grams: "10", purity: "0.75" }
    [ { grams: "0" }, { purity: "1.1" }, { grams: "NaN" }, { disposed_on: (Date.current - 1).iso8601 } ].each do |invalid|
      assert_raises(ActiveRecord::RecordInvalid) { zakat_writer(user, Date.current).save_metal(nil, attributes.merge(invalid)) }
    end
    assert_not Zakat::Profile.exists?(user:)
  end

  test "metal edits remain private to the effective user and preserve revisions" do
    user = users(:empty)
    zakat_writer(user, Date.current).save_metal(nil, name: "Silver", metal: "silver", currency: "USD",
      ownership_share: "1", grams: "100", purity: "0.925")
    input = Zakat::Profile.find_by!(user:).metal_inputs.sole
    assert_raises(ActiveRecord::RecordNotFound) do
      zakat_writer(users(:family_admin), Date.current).delete_metal(input.id)
    end
    assert input.reload
    assert_equal 1, input.profile.reload.input_revision
  end
end
