require_relative "../../support/zakat_unit_helper"
require_relative "../../../app/models/zakat/monthly_series" unless defined?(Rails) && Rails.respond_to?(:application)

class Zakat::MonthlySeriesTest < Minitest::Test
  include ZakatUnitData

  def test_each_month_is_a_separate_dated_annual_projection_and_backdated_edits_are_read_again
    corrected = false
    reader = lambda do |requested_date:, **|
      amount = corrected && requested_date.month == 6 ? 8000 : 12000
      input = practical_input(items: [ cash(amount, date: requested_date) ], threshold: false)
      input.with(requested_date:, assessment_date: requested_date)
    end
    series = Zakat::MonthlySeries.new(user: nil, on: Date.new(2026, 12, 5), reader:)
    points = series.call

    assert_equal 12, points.size
    assert_equal Date.new(2025, 12, 31), points.first.date
    assert_equal Date.new(2026, 11, 30), points.last.date
    assert points.all? { |point| point.date == point.result.assessment_date }
    assert_equal BigDecimal("300"), points.find { |point| point.date.month == 6 }.result.estimated_amount

    corrected = true
    updated = series.call
    assert_equal BigDecimal("200"), updated.find { |point| point.date.month == 6 }.result.estimated_amount
    assert_equal BigDecimal("300"), updated.last.result.estimated_amount
  end
end
