require_relative "../../support/zakat_unit_helper"

class Zakat::LunarCalendarTest < Minitest::Test
  def test_civil_hijri_anniversary_uses_the_same_hijri_date_in_a_355_day_year
    assert_equal Date.new(2025, 3, 1), Zakat::LunarCalendar.anniversary(Date.new(2024, 3, 11))
  end

  def test_civil_hijri_anniversary_uses_a_354_day_year_and_clamps_last_day
    assert_equal Date.new(2026, 2, 18), Zakat::LunarCalendar.anniversary(Date.new(2025, 3, 1))
  end
end
