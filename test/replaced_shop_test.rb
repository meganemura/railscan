# frozen_string_literal: true

require "test_helper"

# On the booted shop with types from bodies on: a mailer's variable that
# a `||=` fills right after a write that can store nil has no nil in its
# type, and keeps it in a mailer whose rescue_from handler can run after
# the action raised and read the variable.
class ReplacedShopTest < Minitest::Test
  MAILER = <<~RUBY
    class CouponMailer < ActionMailer::Base
      def offer(code)
        @coupon = Coupon.where(code: code).first unless code.nil?
        @coupon ||= Coupon.new(code: "WELCOME")
        mail(to: "customer@example.com", subject: @coupon.code)
      end
    end
  RUBY

  RESCUED = <<~RUBY
    class RescuedCouponMailer < ActionMailer::Base
      rescue_from ArgumentError, with: :report

      def offer(code)
        @coupon = Coupon.where(code: code).first unless code.nil?
        @coupon ||= Coupon.new(code: "WELCOME")
        mail(to: "customer@example.com", subject: @coupon.code)
      end

      private

      def report = @coupon
    end
  RUBY

  def test_a_nil_that_the_next_line_replaces_leaves_the_type
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/mailers/coupon_mailer.rb", MAILER)
      Probe.write(dir, "app/mailers/rescued_coupon_mailer.rb", RESCUED)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err

      plain = File.read(File.join(dir, "sig/sigfactory/coupon_mailer.rbs"))
      rescued = File.read(File.join(dir, "sig/sigfactory/rescued_coupon_mailer.rbs"))
      assert_includes plain, "@coupon: ::Coupon | ::Coupon & ::Coupon::_Unsaved\n"
      assert_includes rescued, "@coupon: ::Coupon | ::Coupon & ::Coupon::_Unsaved | nil\n"
    end
  end
end
