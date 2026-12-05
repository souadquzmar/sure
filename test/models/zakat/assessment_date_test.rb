require_relative "../../support/zakat_unit_helper"
require "ostruct"
unless defined?(Rails) && Rails.respond_to?(:application)
  require_relative "../../../app/models/zakat/assessment_reader"
  require_relative "../../../app/models/zakat/practical_reader"
end

class Zakat::AssessmentDateTest < Minitest::Test
  def test_practical_snapshots_use_the_selected_month_even_after_an_earlier_anniversary
    reader = Zakat::PracticalReader.allocate
    reader.instance_variable_set(:@requested_date, Date.new(2026, 11, 30))
    settings = OpenStruct.new(lunar_anniversary_on: Date.new(2026, 3, 1))

    assert_equal Date.new(2026, 11, 30), reader.send(:effective_assessment_date, settings)
  end

  def test_strict_v1_retains_its_original_anniversary_cap
    reader = Zakat::AssessmentReader.allocate
    reader.instance_variable_set(:@requested_date, Date.new(2026, 11, 30))
    settings = OpenStruct.new(lunar_anniversary_on: Date.new(2026, 3, 1))

    assert_equal Date.new(2026, 3, 1), reader.send(:effective_assessment_date, settings)
  end
end
