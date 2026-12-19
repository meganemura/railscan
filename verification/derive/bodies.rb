# frozen_string_literal: true

module Bodies
  # This optional view describes direct normal return, not Class#new.
  def body_result(r)
    owner,kind,name = r[:key]
    return unless name == :initialize && kind == :instance && r[:types].last == "void"
    text = r[:body]
    slot = r[:slots]-1
    id = [r[:path],r[:site][1],slot].join("@")
    deps = ["body-only/direct initialize result","Ruby initialize return ignored by new"]
    if text.lines.all? { _1.strip.match?(/\A@\w+ = \w+\z/) }
      last = text.lines.last.strip.split.last
      arg = r[:params].index { _1.split(/[ :]/).first == last }
      return unless arg
      source = @plans[[r[:path],r[:site][1],arg].join("@")]
      return unless source
      @plans[id] = source.merge(id:id,slot:slot,via:source[:via]+["lastAssignment"],
        deps:source[:deps]+deps+["Ruby ivar assignment returns RHS","argument/#{source[:id]}"])
    elsif text == "super" && RUBY_ENGINE == "ruby" && RUBY_VERSION == "3.4.8" &&
        @sources.include?("class #{owner.delete_prefix("::")} < Data.define(")
      add(r,slot,"nilSuper",deps+["CRuby 3.4.8 Data initialize returns Qnil",
        "struct.c/5122ef7879dd66d9cd6057b775eba103c7a1f079b17e3ba5e007eb142a724ffe"])
    elsif text.match?(/\A@\w+ = \w+\s+super\(\)\z/) &&
        File.read("#{@root}/#{r[:path]}").include?("class #{owner.split("::").last} < ActiveModel::Type::Value") &&
        File.read("#{@root}/Gemfile.lock").lines.map(&:strip).include?("activemodel (8.1.4.1)")
      add(r,slot,"nilSuper",deps+["ActiveModel::Type::Value 8.1.4.1 initialize with no args returns default limit nil"])
    end
  end
end
