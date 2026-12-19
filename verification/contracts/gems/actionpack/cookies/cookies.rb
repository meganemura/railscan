# frozen_string_literal: true

# The contract of request cookies and cookie jars: the parsed header gives
# strings or nil, the jar of a controller is the request's jar, and the
# chained jars are named by their classes. A read from a jar stays `top`.
# README.md beside this file says what it stands on.
#
# Boundary: this file reads the report of the parameter contract and what
# the conformance saw, and writes signatures. It loads no gem of the
# application; cookies_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class Cookies < Contract
    about "Request cookies and cookie jars: the parsed header gives a String or nil, a controller's cookies are the request's jar, " \
      "and permanent, signed, and encrypted give their jars."
    after "controller_tests"

    at_run_time "Rack::HTTP_COOKIE, Rack::RACK_REQUEST_COOKIE_HASH and Rack::RACK_REQUEST_COOKIE_STRING", assumed: "Rack keeps the parsed cookie cache and its source header under these keys. Middleware does not replace the cache."
    at_run_time "@_request and action_dispatch.cookies", assumed: "The controller uses the current request and the request caches its own cookie jar."
    at_run_time "@cookies, @upgraded_cookies, @set_cookies and @delete_cookies", assumed: "The jar keeps string keys from the header and converts each written name to a string."
    at_run_time "@permanent, @signed and @encrypted", assumed: "Each cached jar is the wrapper built by the corresponding accessor."
    at_run_time "serializer", free: "The configured serializer may return any value or fail to load it. The signature leaves the value open."

    stands_on "actionpack",
      "lib/action_controller/base.rb" => ["include Cookies"],
      "lib/action_controller/metal.rb" => ["attr_internal :request", "def set_request!(request) # :nodoc:"],
      "lib/action_controller/metal/cookies.rb" => ["def cookies # :doc:", "request.cookie_jar"],
      "lib/action_dispatch/http/request.rb" => ["include Rack::Request::Helpers"],
      "lib/action_dispatch/middleware/cookies.rb" => [
        "self.cookie_jar = Cookies::CookieJar.build(self, cookies)", "include RequestCookieMethods",
        "@cookies[name.to_s]", "@cookies[name.to_s] = value", "value = options[:value]",
        "@permanent ||= PermanentCookieJar.new(self)", "@signed ||= SignedKeyRotatingCookieJar.new(self)",
        "@encrypted ||= EncryptedKeyRotatingCookieJar.new(self)", "value = serializer.load(dumped)",
        "def each(&block)", "@cookies.each(&block)", "def delete(name, options = {})",
        "return unless @cookies.has_key? name.to_s", "value = @cookies.delete(name.to_s)", "@delete_cookies[name.to_s] = options"
      ]
    stands_on "rack",
      "lib/rack/request.rb" => ["hash.replace Utils.parse_cookies_header(string)", "string = get_header(HTTP_COOKIE)"],
      "lib/rack/utils.rb" => ["def parse_cookies_header(value)", "key, value = cookie.split('=', 2)",
        "cookies[key] = (unescape(value) rescue value) unless cookies.key?(key)"]
    # The jar keeps every name as a String: it starts empty, a write and a
    # delete convert the name with to_s, update stringifies the keys of the
    # hash it takes, and a jar built for a request reads Rack's parsed
    # header, whose keys are Strings. update_cookies_from_jar copies the
    # names of another jar.
    stands_on "actionpack", "lib/action_dispatch/middleware/cookies.rb" => [
      "ActionDispatch::Cookies::CookieJar.build: jar.update(cookies)",
      "ActionDispatch::Cookies::CookieJar#initialize: @cookies = {}",
      "ActionDispatch::Cookies::CookieJar#update: @cookies.update other_hash.stringify_keys",
      "ActionDispatch::Cookies::CookieJar#update_cookies_from_jar: request_jar = @request.cookie_jar.instance_variable_get(:@cookies)"
    ]
    stands_on "activesupport", "lib/active_support/core_ext/hash/keys.rb" => ["Hash#stringify_keys: transform_keys { |k| Symbol === k ? k.name : k.to_s }"]
    # The types the gem ships. A controller's cookies are the request's jar,
    # which the request builds once with CookieJar.build or which a
    # NullCookieJar, a subclass, replaces. each walks the jar's hash and
    # gives it; with no block Hash#each gives an Enumerator over it. A value
    # stays untyped: an in-memory write keeps any object.
    REQUEST = "ActionController::Metal#request"
    JAR = "::ActionDispatch::Cookies::CookieJar"
    gives "ActionController::Cookies#cookies", "() -> #{JAR}",
      by: ["ActionController::Cookies#cookies", "ActionDispatch::RequestCookieMethods#cookie_jar", "ActionDispatch::Cookies::CookieJar.build"],
      through: REQUEST
    # A test that includes TestProcess answers cookies ahead of the
    # controller's, as it does flash and session, with a jar it builds once
    # over its request's cookies and keeps in @cookie_jar, which no other
    # def of the gem writes.
    stands_on "actionpack", "lib/action_dispatch/testing/test_process.rb" => [
      "ActionDispatch::TestProcess#cookies: @cookie_jar ||= Cookies::CookieJar.build(@request, @request.cookies)"
    ]
    gives "ActionDispatch::TestProcess#cookies", "() -> #{JAR}",
      by: ["ActionDispatch::TestProcess#cookies", "ActionDispatch::Cookies::CookieJar.build"], keeps: "@cookie_jar"
    # A view reads cookies through the `helper_method :cookies` that the
    # controller's module writes into ActionController::Base::HelperMethods,
    # a def that sends cookies to the view's controller, and a view that
    # holds no such module through a `delegate` line to the controller,
    # which raises there, since a controller's cookies are private. Both
    # give what the controller's cookies give, so both stand on
    # ActionController::Cookies#cookies and fall with it, and an app's own
    # cookies on a controller answers ahead of it and takes both away
    # (calls:). TestProcess#cookies is named too: it answers ahead of the
    # controller's in a test's controller with the same type.
    stands_on "actionview", "lib/action_view/helpers/controller_helper.rb" => []
    stands_on "actionpack", "lib/action_controller/metal/cookies.rb" => []
    stands_on "activesupport",
      "lib/active_support/core_ext/module/delegation.rb" => ["def delegate(*methods, to: nil, prefix: nil, allow_nil: nil, private: nil)"],
      "lib/active_support/delegation.rb" => ["ActiveSupport::Delegation::<<self#generate: owner.module_eval(method_def.join(\";\"), file, line)"]
    stands_on "actionpack", "lib/abstract_controller/helpers.rb" => [
      "AbstractController::Helpers::ClassMethods#helper_method: _helpers_for_modification.class_eval <<~ruby_eval.lines.map(&:strip).join(\";\"), file, line"
    ]
    CONTROLLERS = ["ActionController::Cookies#cookies", "ActionDispatch::TestProcess#cookies", "ActionDispatch::RequestCookieMethods#cookie_jar",
      "ActionDispatch::Cookies::CookieJar.build"].freeze
    gives "ActionView::Helpers::ControllerHelper#cookies", "() -> #{JAR}",
      defined_by: "delegate(*CONTROLLER_DELEGATES, to: :controller)", shape: "(*untyped, **untyped)",
      by: ["Module#delegate", "ActiveSupport::Delegation::<<self#generate", *CONTROLLERS], calls: ["ActionController::Cookies#cookies"]
    gives "ActionController::Base::HelperMethods#cookies", "() -> #{JAR}",
      defined_by: "helper_method :cookies", shape: "(*untyped, **untyped)",
      by: ["AbstractController::Helpers::ClassMethods#helper_method", *CONTROLLERS], calls: ["ActionController::Cookies#cookies"]
    EACH = "() { ([::String, untyped]) -> void } -> ::Hash[::String, untyped] " \
      "| () -> ::Enumerator[[::String, untyped], ::Hash[::String, untyped]]"
    gives "ActionDispatch::Cookies::CookieJar#each", EACH,
      by: %w[#each #initialize #[]= #update #update_cookies_from_jar .build].map { "ActionDispatch::Cookies::CookieJar#{_1}" } + ["Hash#stringify_keys"]
    # It reads the header and the jars of a request on the booted application.
    observed_by "cookies_conformance"
    assumes "standard Rails request and cookie dispatch", "Rack cookie cache derives from an HTTP header",
      "no middleware or application replacement of Rack's parsed cookie cache", "the request's action_dispatch.cookies header holds a CookieJar, as cookie_jar and forgery protection write it", "to_s of a cookie name gives a String"

    # each yields names as strings: the jar keeps each name as a string,
    # from the header and from each write. delete gives the value it
    # removed, or nil for a name the jar lacks, so it reads as top.
    SIGNATURES = <<~RBS
      module ::ActionDispatch
        class Request
          def cookies: () -> ::Hash[::String, ::String?]
          def cookie_jar: () -> ::ActionDispatch::Cookies::CookieJar
        end
        class Cookies
          type cookie_name = ::String | ::Symbol
          module ChainedCookieJars
            def permanent: () -> ::ActionDispatch::Cookies::PermanentCookieJar
            def signed: () -> ::ActionDispatch::Cookies::SignedKeyRotatingCookieJar
            def encrypted: () -> ::ActionDispatch::Cookies::EncryptedKeyRotatingCookieJar
          end
          class CookieJar
            include ChainedCookieJars
            def []: (cookie_name) -> top
            def []=: (cookie_name, top) -> void
            def each: #{EACH}
            def delete: (cookie_name, ?::Hash[untyped, untyped]) -> top
          end
          class AbstractCookieJar
            include ChainedCookieJars
            def []: (cookie_name) -> top
            def []=: (cookie_name, top) -> void
          end
          class PermanentCookieJar < AbstractCookieJar
          end
          class SignedKeyRotatingCookieJar < AbstractCookieJar
          end
          class EncryptedKeyRotatingCookieJar < AbstractCookieJar
          end
        end
      end
      class ::ActionController::Base
        def request: () -> ::ActionDispatch::Request
        private def cookies: () -> ::ActionDispatch::Cookies::CookieJar
      end
    RBS

    def self.write(page)
      # The controllers are declared with their parents by the parameter
      # contract; with no such ancestry there is no controller to type.
      page.stop("no verified controller ancestry") unless page.wrote("strong_parameters")
      page.observed(walked: WALKED, deleted: DELETED)
      page.add(SIGNATURES)
      page.note(unresolved_values: ["in-memory jar writes can hold arbitrary Ruby objects", "decoded values depend on the serializer and writers"])
    end

    # What the conformance must see for each and delete: each yields the
    # names as strings with their values and gives the hash it walked, and
    # delete gives the value it removed, then nil for a name the jar lacks.
    WALKED = [[%w[one 1], %w[two 2]], "Hash"].freeze
    DELETED = ["1", nil].freeze

    SIGNED = "::ActionDispatch::Cookies::SignedKeyRotatingCookieJar"

    def self.examples(probe, _report)
      probe.inherits "::ActionController::Base"
      probe.accepts 'request.cookies["flag"]', as: "::String?"
      probe.accepts "cookies.permanent.signed", as: SIGNED
      probe.accepts "cookies.encrypted", as: "::ActionDispatch::Cookies::EncryptedKeyRotatingCookieJar"
      probe.accepts "cookies[:count] = 42", as: "void"
      probe.accepts 'cookies.each { |name, _value| name.start_with?("a") }', as: "::Hash[::String, untyped]"
      probe.accepts "cookies.delete(:count)", as: "top"
      probe.refuses "cookies.delete(:count)", as: "::String?"
      probe.refuses 'request.cookies["flag"]', as: "::String"
      probe.refuses "cookies[:count]", as: "::String?"
      probe.refuses "cookies.signed[:count]", as: "::String?"
    end

    # The kind of a value the conformance saw, as the model names it.
    def self.kind(value)
      case value
      when NilClass then ".missing"
      when String then ".text"
      when Integer then ".number"
      when TrueClass, FalseClass then ".boolean"
      else ".object"
      end
    end

    def self.certify(lean, report, signatures)
      option = ->(value) { value.nil? ? "none" : "(some #{lean.word(value)})" }
      seen = report.fetch("observations")
      wire, absent = seen.fetch("initial")
      jar, permanent, signed, encrypted, permanent_signed = Array(seen["jars"])
      observed = lean.record(wire: kind(wire), absent: kind(absent), raw: kind(seen["in_memory"]), roundTrip: kind(seen["after_wire"]),
        signed: kind(seen["signed_false"]), encrypted: kind(seen["encrypted"]), invalid: kind(seen.fetch("invalid").first),
        jarClass: option.(jar), permanentClass: option.(permanent), signedClass: option.(signed),
        encryptedClass: option.(encrypted), permanentSignedClass: option.(permanent_signed))
      chain = "ActionDispatch::Cookies::ChainedCookieJars"
      written = lean.record(
        requestCookies: option.(signatures.returns("ActionDispatch::Request", :cookies)),
        requestCookieJar: option.(signatures.returns("ActionDispatch::Request", :cookie_jar)),
        controllerCookies: option.(signatures.returns("ActionController::Base", :cookies)),
        cookieJarRead: option.(signatures.returns("ActionDispatch::Cookies::CookieJar", :[])),
        abstractJarRead: option.(signatures.returns("ActionDispatch::Cookies::AbstractCookieJar", :[])),
        permanent: option.(signatures.returns(chain, :permanent)),
        signed: option.(signatures.returns(chain, :signed)),
        encrypted: option.(signatures.returns(chain, :encrypted)))
      lean.decide "accepts", observed, written, about: "The written cookie signatures against what the conformance saw."
    end
  end
end
