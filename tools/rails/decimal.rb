# frozen_string_literal: true

# Exercise the BigDecimal version and the extensions loaded by the Redmine bundle.
require "bigdecimal"
require "bigdecimal/util"
require "active_support/core_ext/big_decimal/conversions"
require "active_support/core_ext/object/try"

puts BigDecimal::VERSION
price = BigDecimal("19.95")
tax = BigDecimal("0.0825")
p [(3 * price).to_s("F"), (price * 3).to_s("F"), ((1 + tax) * price * 3).round(2).to_s("F")]
p [Float(price), Integer(price), price.to_r, price.frozen?, price.precision_scale]
p [(BigDecimal("0.1") + BigDecimal("0.2")).to_s("F"), (BigDecimal("100.01") - 1).to_s("F")]
p BigDecimal("1000010.12345678").to_s("5F")
p [BigDecimal("1.005").round(2, :half_even).to_s("F"), BigDecimal("-1.015").round(2, :half_even).to_s("F")]
p [BigDecimal("-0").sign, BigDecimal("-0") == 0, BigDecimal("NaN").nan?, BigDecimal("Infinity").infinite?]
p [BigDecimal("1e200").exponent, BigDecimal("1e-200").precision_scale, BigDecimal("bad", exception: false)]
p [BigDecimal(1).div(3, 12).to_s, BigDecimal(Rational(1, 7), 18).to_s]
q, r = BigDecimal("5.5").divmod(BigDecimal("2"))
p [q.class, q, r.to_s("F")]
amount = BigDecimal("12.340")
p [amount.to_s, amount.to_s("E"), amount.try(:to_s, "F"), nil.try(:to_d)]
p ["19.95".to_d.to_s, (BigDecimal(2)**4).to_s, BigDecimal(2).sqrt(16).to_s]
