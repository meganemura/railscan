# frozen_string_literal: true

# The file `bin/rails runner` loads inside the app: reflect, and write the
# facts to the path railscan gave.
require_relative "reflect"

Railscan::Reflect.write(ARGV.fetch(0))
