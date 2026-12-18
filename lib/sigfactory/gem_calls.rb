# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "json"
require "set"
require_relative "parameters"

module Sigfactory
  # Research, on only with SIGFACTORY_GEM_CALLS: the app's calls into the
  # gems whose signatures were derived from their own code (lemmas), as the
  # derivation of each gem reads them back to type its public parameters
  # from what this app passes (Workspace#app_calls on the gem's side). It is
  # pure: the calls the checker reached, the names in the checked text, and
  # the classes and modules the lemmas declare in; the document out. It
  # knows no checker, no file, and no Rails.
  #
  # The document is a claim about every call the app makes, so a method is
  # complete only when every call of its bare name in the checked code is
  # one the checker resolved: a call it could not resolve may reach the
  # method with arguments nobody saw. A symbol or a string of the name, and
  # a call of the send family whose name is no literal, go with it as
  # names, which the gem's side reads as Parameters reads its own. The
  # digest names the whole document: a lemma derived from another one no
  # longer stands for the app.
  module GemCalls
    # @rbs calls: Array[Parameters::Call]
    # @rbs names: Array[Parameters::Name]
    # @rbs owners: Set[String]
    #: (Array[Parameters::Call], Array[Parameters::Name], Set[String]) -> Hash[String, untyped]
    def self.document(calls, names, owners)
      by_name = calls.group_by(&:name)
      targets = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Parameters::Call]]
      calls.each do |call|
        next unless call.kind == "typed"

        call.reached.each { |target| targets[target] << call if owners.include?(owner_of(target)) }
      end
      methods = targets.sort.map do |target, reaching|
        name = target[/[#.]([^#.]+)\z/, 1].to_s
        open = by_name.fetch(name, []).reject { _1.kind == "typed" && !_1.reached.empty? }
        {
          "target" => target, "complete" => open.empty?, "open" => open.map { "#{_1.path}:#{_1.line} (#{_1.kind})" }.uniq.first(5),
          "calls" => reaching.sort_by { [_1.path, _1.line] }.map do |call|
            { "site" => "#{call.path}:#{call.line}", "arguments" => call.arguments.map(&:last), "keywords" => call.keywords, "spread" => call.spread, "checked" => true }
          end
        }
      end
      called = targets.keys.to_set { _1[/[#.]([^#.]+)\z/, 1].to_s }
      kept = names.select { |name| name.name.nil? || called.include?(name.name.to_s) }.map do |name|
        { "site" => "#{name.path}:#{name.line}", "owner" => name.owner, "name" => name.name, "how" => name.how, "passes" => name.passes }
      end
      body = { "methods" => methods, "names" => kept }
      { "app" => body.merge("digest" => Digest::SHA256.hexdigest(JSON.generate(body))) }
    end

    # The class or module a target is a method of: "::A::B" of "::A::B#x"
    # and of "::A::B.x".
    # @rbs target: String
    #: (String) -> String
    def self.owner_of(target) = target.sub(/[#.][^#.]+\z/, "")
  end
end
