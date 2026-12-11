# frozen_string_literal: true

# The file `bin/rails runner` loads inside the app: reflect, and write the
# facts to the path railscan gave, answering the request in the file it gave.
require_relative "reflect"

Railscan::Reflect.write(ARGV.fetch(0), ARGV.fetch(1))
