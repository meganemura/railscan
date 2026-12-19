# frozen_string_literal: true

# Makes a mailer of its own in the booted application and delivers its
# actions as an app does, with each way a delivery can end. It hands the
# contract the class of what deliver_now gave on each.

require_relative "../../../conformance"

module MessageDeliveryConformance
end

Contracts::Conformance.run("message_delivery", plan: :required) do |check|
  require "action_mailer"

  made = lambda do |&body|
    mailer = Class.new(ActionMailer::Base) do
      self.delivery_method = :test
      default from: "parcels@example.com"
      define_method(:notice) { mail(to: "customer@example.com", subject: "Parcel") { |format| format.text { render plain: "Where is it?" } } }
      define_method(:silent) { nil }
    end
    mailer.class_eval(&body) if body
    mailer
  end
  MessageDeliveryConformance.const_set(:ParcelMailer, made.call)
  MessageDeliveryConformance.const_set(:HaltedMailer, made.call { before_deliver { throw :abort } })
  MessageDeliveryConformance.const_set(:UnyieldedMailer, made.call { around_deliver { |_mailer, _block| :skipped } })
  MessageDeliveryConformance.const_set(:RescuedMailer, made.call do
    rescue_from(ArgumentError) { :handled }
    before_deliver { raise ArgumentError }
  end)

  classes = check.observing do
    mailed = MessageDeliveryConformance::ParcelMailer.notice.deliver_now
    check.holds("deliver_now gives the message it delivered") { mailed.is_a?(Mail::Message) && mailed.subject == "Parcel" }
    halted = MessageDeliveryConformance::HaltedMailer.notice.deliver_now
    unyielded = MessageDeliveryConformance::UnyieldedMailer.notice.deliver_now
    silent = MessageDeliveryConformance::ParcelMailer.silent.deliver_now
    rescued = MessageDeliveryConformance::RescuedMailer.notice.deliver_now
    check.holds("a rescue_from handler's own value is dropped for the error it took") { rescued.instance_of?(ArgumentError) }
    check.holds("deliver_now is the method of the locked Action Mailer") do
      file = File.join(Gem.loaded_specs.fetch("actionmailer").full_gem_path, "lib/action_mailer/message_delivery.rb")
      ActionMailer::MessageDelivery.instance_method(:deliver_now).source_location&.first == file
    end
    { "mailed" => mailed.class.name, "rescued" => (rescued.is_a?(Exception) ? "Exception" : rescued.class.name), "halted" => halted.class.name, "unyielded" => unyielded.class.name, "silent" => silent.class.name }
  end
  check.saw(classes:)
end
