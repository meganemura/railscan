# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

class Generator
  require_relative "registrations"
  include Registrations
  require_relative "bodies"
  include Bodies
  require_relative "dependencies"
  include Dependencies
  def initialize(root, out, inputs = nil)
    @root,@out = root,out
    @sig = "#{root}/sig/sigfactory"
    @facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
    raise unless @facts.fetch("types_from_bodies") && Dir.children("#{root}/sig") == ["sigfactory"]
    @models = @facts.fetch("models").to_h { [_1.fetch("name"),_1] }
    @index = Inventory.index(@sig)
    @rows = Inventory.measure(root,@sig)
    @registrations = registrations(inputs)
    @plans = {}
    @library = Dir["#{root}/vendor/**/*.rb"].sort.map { File.read(_1) }.join("\n")
    @sources = Dir["#{root}/{app,config}/**/*.rb"].sort.map { File.read(_1) }.join("\n")
    @schema = File.read("#{root}/db/schema.rb")
    @snapshot = Digest::SHA256.hexdigest(@sources+@schema)
    @lock = Digest::SHA256.file("#{root}/Gemfile.lock").hexdigest
    @boot = Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest
    @vendor = Digest::SHA256.hexdigest(@library)
  end

  # A plan says what API domain the caller accepts, or what all
  # normal returns produce. No inferred entry is a product approval.
  def add(r, slot, rule, evidence, fact = "", via = [])
    return unless r[:member] && (r[:types][slot] == "untyped" || (rule == "nilSuper" && r[:types][slot] == "void"))
    slot = r[:slots]-1 if slot == -1
    id = [r[:path],r[:site][1],slot].join("@")
    @plans[id] ||= {id:id, rule:rule, fact:fact, via:via, models:[], wanted:[],
      deps:["api/#{rule}","normal_dispatch","no_external_mutation","lock/#{@lock}",
        "boot/#{@boot}","source/#{r[:sha]}","app/#{@snapshot}",*evidence].uniq,
      owner:r[:key],site:r[:site],body:r[:body],slot:slot,confirmed:false}
  end

  def simple(r)
    owner,_,name = r[:key]
    text = r[:body]
    rule = case text
           when /\A:[a-z_]+\z/
             return add(r,-1,"literal",["symbol literal"],text)
           when /\A\[.*\]\.hash\z/ then "hash"
           when /\A\w+\.to_s\z/ then "stringConversion"
           when /\A\w+\.(?:is_a|instance_of)\?\(.+\) && .+ == .+\z/
             return add(r,-1,"comparison",["Ruby equality returns bool"])
           when /\A\w+ > \d+\z/
             return add(r,-1,"comparison",["receiver is an ordinary comparable number"])
           when /\A\w+\.join\(.+\)\z/
             return add(r,-1,"join",["Ruby Array#join on ordinary message array"])
           when /\Aself\.\w+ = Integer\(\w+, exception: false\) \|\| 0\z/
             return add(r,-1,"integerConversion",["Kernel.Integer or integer fallback","writer body via method call"])
           when "model_name.human" then "humanName"
           when "super&.upcase"
             return add(r,-1,"stringCast",["ActiveModel::Type::String#cast","#{owner} superclass","nil input possible"],"",["nullable"]) if @sources.include?("class #{owner.delete_prefix("::")} < ActiveModel::Type::String")
           when "super.uniq"
             return add(r,-1,"errors",["prepend ActiveModel::Errors","full_messages returns Array[String]","Array#uniq"]) if name == :full_messages && @sources.include?("ActiveModel::Errors.prepend #{owner.delete_prefix("::")}")
           when /\A[A-Z]\w*(?:::\w+)*\z/
             key = text.split("::").last
             defs = (@sources+"\n"+@library).lines.grep(/^\s*#{Regexp.escape(key)} = /)
             if defs.one? && defs.first.match?(/= "[^"]*"\s*$/)
               return add(r,-1,"constant",["unique lexical constant/#{text}",defs.first.strip],"::String")
             elsif defs.one? && defs.first.include?("= %w[")
               return add(r,-1,"constant",["vendor/#{@vendor}",defs.first.strip],"::String",["array"])
             end
           end
    add(r,-1,rule,["ordinary Ruby/Rails #{rule}"]) if rule
  end

  def rails(r)
    owner,_,name = r[:key]
    text = r[:body]
    model = owner.delete_prefix("::").split("::").first
    if owner.end_with?("::ClassMethods") && (m = /\A(\w+)\.count\z/.match(text))
      add(r,-1,"count",["scope/#{model}/#{m[1]}","ungrouped ActiveRecord count"]) if @sources.include?("scope :#{m[1]},") && @models.key?(model)
    end
    if owner.include?("::_Scope_") && text.start_with?("order(") && @models[model]&.fetch("scope_extensions")&.any? { _1["scope"] == owner.split("_Scope_").last }
      add(r,-1,"associationTarget",["scope on #{model}","relation order preserves model"],"::#{model}",["relation"])
    end
    if (m = /\ARails\.application\.config\.(\w+)\z/.match(text))
      if @facts["config_options"].include?(m[1]) && @sources.lines.grep(/^\s*config\.#{m[1]} = "[^"]*"\s*$/).one?
        add(r,-1,"constant",["config/#{m[1]}","string assignment remains effective"],"::String")
      end
    end
    if (route = @facts["route_helpers"].find { text.include?("#{_1}(") })
      evidence = ["routes/#{route}","generated helper in active receiver, valid path arguments"]
      add(r,-1,"route",evidence) if text.match?(/\ARails\.application\.routes\.url_helpers\.\w+\(.+\)\z/)
      add(r,-1,"link",evidence+["ActionView link_to returns string subtype"]) if text.start_with?("link_to(")
    end
    if (call = /([A-Z]\w*(?:::\w+)*)\.find_by!\((\w+): (\w+)\)/.match(text))
      table,col,arg = call.captures
      entry = @models[table]
      attr = entry&.fetch("attributes")&.find { _1["name"] == col }
      return unless attr && attr["reads"]
      deps = ["model/#{table}/#{col}","ActiveRecord.find_by! hit or raise","ordinary scope","stock argument handling"]
      ms = @index[["::#{table}",:singleton,:find_by!]]
      if ms.one? && r[:params] == [arg] && text.scan(/\b#{arg}\b(?!:)/).size == 1
        domains = ms.first.last.overloads.filter_map { _1.method_type.type.optional_keywords[col.to_sym]&.type&.to_s }.uniq
        if domains.one? && Inventory.concrete?(domains.first)
          add(r,0,"input",deps+["single use forwards #{arg} to named keyword","schema/#{attr}","keyword overload of #{table}.find_by!"],"(#{domains.first})",["forward"])
        end
      end
      method = text.delete_prefix(call[0]).delete_prefix(".")
      if text.start_with?(call[0]) && method.match?(/\A\w+\?\z/)
        entry["associations"].each do |assoc|
          next unless assoc["collection"] && @library.match?(/def #{Regexp.escape(method)} = #{assoc["name"]}\.exists\?\(/)
          add(r,-1,"exists",deps+["vendor/#{@vendor}","lookup/#{table}##{method}","association/#{assoc["name"]}","stock proxy exists?","argument and callback noninterference"],"",["normal"])
        end
      end
    end
  end

  def vendor(r)
    text = r[:body]
    deps = ["vendor/#{@vendor}","matching vendor definition, active mixins and constants"]
    case text
    when /\A(?:[A-Z]\w*(?:::\w+)*\.)?(\w+)\([^()]*\)\z/
      selector = Regexp.last_match(1)
      if @library.match?(/^\s*def (?:self\.)?#{selector}\([^)]*\) = "/)
        add(r,-1,"interpolation",deps+["vendor literal return/#{selector}"],"",["forward"])
      end
      if (m = /\A(\w+)\.(\w+)\(\w+\)\z/.match(text)) && @models.key?(m[1]) && @library.match?(/def #{m[2]}\(\w+\) = find_by\(/)
        add(r,-1,"associationTarget",deps+["lookup on #{m[1]}","ordinary find_by hit or nil"],"::#{m[1]}",["nullable"])
      end
    when /\A\d+\.(\w+)\z/
      sel = Regexp.last_match(1)
      add(r,-1,"integerProduct",deps+["Integer extension/#{sel}"]) if @library.match?(/def #{sel} = self \* \d+$/)
    when /\ATime\.(\w+)\z/
      sel = Regexp.last_match(1)
      add(r,-1,"timeShift",deps+["Time.now plus seconds"]) if @library.match?(/def self\.#{sel} = now \+ \d+$/)
    when /\AString\(.+\)\.\w+\? && String\(.+\)\.\w+\?\(.+\)\z/
      if @library.include?("= match?(") && @library.include?(":start_with?")
        add(r,-1,"predicate",deps+["String match? and start_with? return boolean"])
      end
    end
  end

  require_relative "context"
  include Context
  def emit
    raise "existing output" if File.exist?("#{@out}/plan.json")
    @rows.each do |r|
      next unless r[:member] && r[:body]
      simple(r)
      rails(r)
      vendor(r)
      context(r) if respond_to?(:context)
      body_result(r) if ENV["BODY"] == "1"
    end
    connect
    File.write("#{@out}/plan.json",JSON.pretty_generate(@plans.values))
    File.write("#{@out}/before.json",JSON.pretty_generate(@rows.map { _1.except(:member,:node) }))
  end
end
Generator.new(*ARGV).emit if $PROGRAM_NAME == __FILE__
