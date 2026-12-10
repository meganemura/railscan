# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "minitest", "6.0.6"

# hegeltest needs Ruby 3.4; CI runs the property tests there only.
group :hegel do
  gem "hegeltest", "0.5.8"
end

# CI checks lib/ with Steep against the signatures rbs-inline writes. Steep
# is also the runtime dependency; this pins the version the tests run.
group :types do
  gem "steep", "2.1.0", require: false
  gem "rbs-inline", "0.14.0", require: false
end
