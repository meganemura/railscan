# frozen_string_literal: true

# The contract of what a message delivery's deliver_now gives: the
# Mail::Message it delivered, the error a rescue_from handler took,
# false where a before_deliver callback halted, and nil where an
# around_deliver callback never yielded or the action never called mail. README.md beside this file says what it
# stands on.
#
# Boundary: this file reads what the conformance saw and writes
# signatures. It loads no gem of the application;
# message_delivery_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class MessageDelivery < Contract
    about "What deliver_now gives: the delivered Mail::Message, the error a rescue_from handler took, false where a callback halted, or nil."
    after "mailer_mail"

    stands_on "actionmailer",
      "lib/action_mailer/message_delivery.rb" => [
        "ActionMailer::MessageDelivery#deliver_now: message.deliver",
        "ActionMailer::MessageDelivery#message: __getobj__",
        "ActionMailer::MessageDelivery#__getobj__: @mail_message ||= processed_mailer.message",
        "ActionMailer::MessageDelivery#processed_mailer: mailer.process @action, *@args"
      ],
      "lib/action_mailer/parameterized.rb" => ["ActionMailer::Parameterized::MessageDelivery#processed_mailer: mailer.process @action, *@args"],
      "lib/action_mailer/rescuable.rb" => ["ActionMailer::Rescuable#handle_exceptions: rescue_with_handler(exception) || raise"],
      "lib/action_mailer/base.rb" => ["ActionMailer::Base::NullMail#method_missing: nil"]
    stands_on "activesupport", "lib/active_support/rescuable.rb" => [
      "ActiveSupport::Rescuable#rescue_with_handler: self.class.rescue_with_handler exception, object: self",
      "ActiveSupport::Rescuable::ClassMethods#rescue_with_handler: handler.call exception",
      "ActiveSupport::Rescuable::ClassMethods#rescue_with_handler: exception"
    ]
    stands_on "activesupport", "lib/active_support/callbacks.rb" => [
      "ActiveSupport::Callbacks#run_callbacks: env = Filters::Environment.new(self, false, nil)",
      "ActiveSupport::Callbacks#run_callbacks: env.value = !env.halted && (!block_given? || yield)"
    ]
    stands_on "mail", "lib/mail/message.rb" => ["Mail::Message#deliver: delivery_handler.deliver_mail(self) { do_delivery }"]
    at_run_time "the mailers' rescue_from handlers", free: "a handler's own value is dropped: rescue_with_handler gives the error it handled, " \
      "or the cause it handled, so the type names Exception whatever handlers the mailers have"
    at_run_time "the mailer's deliver callbacks", free: "a before_deliver callback that halts makes run_callbacks give false, and an around_deliver " \
      "callback that never yields leaves its value nil: both are in the type, whatever callbacks the mailer has"
    at_run_time "the mailer's message", free: "it reads the message through Action Mailer's reader, which the mailer mail contract types, and takes " \
      "its writers: a NullMail, which process leaves after an action that never called mail, answers deliver with nil"
    # It makes a mailer in the booted application and delivers its actions.
    observed_by "message_delivery_conformance"
    assumes "the app does not hand a message delivery another message with __setobj__"

    TYPE = "() -> (::Mail::Message | ::Exception | false | nil)"
    BY = [
      "ActionMailer::MessageDelivery#deliver_now", "ActionMailer::MessageDelivery#message", "ActionMailer::MessageDelivery#__getobj__",
      "ActionMailer::MessageDelivery#processed_mailer", "ActionMailer::Parameterized::MessageDelivery#processed_mailer", "ActionMailer::Rescuable#handle_exceptions", "ActiveSupport::Rescuable#rescue_with_handler",
      "ActiveSupport::Rescuable::ClassMethods#rescue_with_handler", "ActiveSupport::Callbacks#run_callbacks",
      "Mail::Message#deliver", "ActionMailer::Base::NullMail#method_missing"
    ].freeze

    # deliver_now gives what handle_exceptions gives: the block's value, or,
    # where a rescue_from handler takes the error, what rescue_with_handler
    # gives, the error it handled (the one raised or one of its causes). The block gives what run_callbacks gives: false where a
    # before callback halted, nil where an around callback never yielded,
    # else what message.deliver gives. message is the processed mailer's
    # message, which Mail::Message#deliver gives back as self and a
    # NullMail answers with nil from method_missing. A class of the app
    # that answers one of those names ahead after the boot changes what
    # the body gives, so the member is closed over them. The delivery of a
    # parameterized mailer answers processed_mailer ahead with a def that
    # also sets the params, which is read too.
    gives "ActionMailer::MessageDelivery#deliver_now", TYPE, by: BY, through: "ActionMailer::Base#message",
      calls: BY.drop(1), closed: true

    # What the conformance must see: the class of what deliver_now gave for
    # each way a delivery ends. A handled error is written as Exception, the
    # class the type names, where it is one.
    CLASSES = { "mailed" => "Mail::Message", "rescued" => "Exception", "halted" => "FalseClass", "unyielded" => "NilClass", "silent" => "NilClass" }.freeze
    SEEN = { "classes" => CLASSES }.freeze

    # Lean holds what the conformance saw to the model: each value is one
    # the type names. A class outside the four is written as another one,
    # so Lean refuses it rather than Ruby, and a row the conformance did not
    # hand over stops here.
    TAGS = { "Mail::Message" => "mail_message", "Exception" => "error", "FalseClass" => "false_value", "NilClass" => "nil_value" }.freeze

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(CLASSES.keys.map { lean.tag(TAGS.fetch(seen.fetch(_1), "other")) }),
        about: "deliver_now gave the delivered Mail::Message, the handled error, false, or nil on each way a delivery ends."
    end

    def self.write(page)
      page.observed(**SEEN)
      return unless page.text.match?(/^class ::ActionMailer::MessageDelivery\b/)

      page.add("class ::ActionMailer::MessageDelivery\n  def deliver_now: #{TYPE}\nend\n")
    end
  end
end
