# frozen_string_literal: true
# A shipped type of a controller method marked closed stands only where
# nothing in the checked code may answer its name ahead after the boot: a
# mixin in a def runs when the def is called, which the booted app never
# saw, and its module may define redirect_to or head.
require_relative "test_helper"

class ClosedWorldContractsTest < Minitest::Test
  def test_a_mixin_in_a_def_takes_the_closed_types_away
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      controller = File.join(dir, "app/controllers/notes_controller.rb")
      File.write(controller, <<~'APP')
        class NotesController < ActionController::Base
          def create
            redirect_to "/notes"
          end

          def done
            head :ok
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(dir, "sig/sigfactory/notes_controller.rbs"))
      assert_match(/def create: .* -> ::Integer$/, text)
      assert_match(/def done: .* -> true$/, text)
      # The shop prepends a module to Active Model's errors, a class that
      # holds none of the controller modules, so a def there answers behind
      # them; a def on Action Controller's base, which includes them,
      # answers ahead.
      typed = File.read(controller)
      File.write(controller, "#{typed}\nclass ActionController::Base\n  def head(...) = super\nend\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(dir, "sig/sigfactory/notes_controller.rbs"))
      assert_match(/def create: .* -> ::Integer$/, text)
      assert_match(/def done: .* -> untyped$/, text)
      File.write(controller, typed)

      File.write(controller, File.read(controller).sub("class NotesController < ActionController::Base\n", <<~'APP'))
        class NotesController < ActionController::Base
          def self.later(helpers)
            include helpers
          end

      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(dir, "sig/sigfactory/notes_controller.rbs"))
      assert_match(/def create: .* -> untyped$/, text)
      assert_match(/def done: .* -> untyped$/, text)
      status, out, err = Shop.sigfactory(dir, "untyped")
      assert_equal 0, status, out + err
      assert_match(%r{answers head ahead of the method it read after the app booted, and app/controllers/notes_controller\.rb:3 may}, out)
    end
  end
end
