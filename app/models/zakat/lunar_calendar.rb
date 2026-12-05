class Zakat::LunarCalendar
  # Civil/tabular Islamic calendar, Friday epoch, 30-year leap cycle.
  # Local moon-sighting dates can differ and are always user-correctable.
  EPOCH = 1_948_440

  def self.anniversary(date)
    year = (30 * (date.jd - EPOCH) + 10_646).div(10_631)
    year -= 1 while start_of(year, 1) > date.jd
    year += 1 while start_of(year + 1, 1) <= date.jd
    month = (1..12).select { |value| start_of(year, value) <= date.jd }.last
    day = date.jd - start_of(year, month) + 1
    following_month = month == 12 ? start_of(year + 2, 1) : start_of(year + 1, month + 1)
    day = [ day, following_month - start_of(year + 1, month) ].min
    Date.jd(start_of(year + 1, month) + day - 1)
  end

  def self.start_of(year, month)
    EPOCH + (year - 1) * 354 + (3 + 11 * year).div(30) + (59 * (month - 1) + 1).div(2)
  end
  private_class_method :start_of
end
