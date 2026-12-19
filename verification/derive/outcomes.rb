# frozen_string_literal: true
require_relative "inventory"
require "open3"

module Outcomes
  extend self
  TYPES = {
    "::String" => %w[string StringProtocol.to_s Array.join Enumerable.map.join ActiveRecord.pluck.join],
    "::Pathname" => %w[Rails.public_path.join],
    "bool" => %w[boolean BooleanEquality BooleanNegation NilPredicate Relation.exists? Relation.empty? Relation.any?],
    "::Integer" => %w[integer IntegerProtocol.to_i Relation.count]
  }
  def exits(node)
    case node
    when Prism::StatementsNode then exits(node.body.last)
    when Prism::ElseNode then exits(node.statements)
    when Prism::IfNode, Prism::UnlessNode
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      exits(node.statements) + exits(other)
    when Prism::ParenthesesNode then exits(node.body)
    when Prism::ReturnNode
      args = node.arguments&.arguments
      args&.one? ? exits(args.first) : ["unknown"]
    when Prism::StringNode, Prism::InterpolatedStringNode then ["string"]
    when Prism::IntegerNode then ["integer"]
    when Prism::TrueNode, Prism::FalseNode then ["boolean"]
    when Prism::CallNode
      return ["unknown"] if node.safe_navigation? || node.block || node.attribute_write?
      op = {to_s:"StringProtocol.to_s",to_i:"IntegerProtocol.to_i",
        :! => "BooleanNegation", :== => "BooleanEquality",nil?:"NilPredicate"}[node.name]
      if node.name == :join
        receiver = node.receiver
        op = "Array.join" if Prism::ArrayNode === receiver
        if Prism::CallNode === receiver && !receiver.safe_navigation? && receiver.receiver
          op = "Enumerable.map.join" if receiver.name == :map && Prism::BlockNode === receiver.block &&
            !receiver.block.breadth_first_search { Prism::BreakNode === _1 }
          op = "ActiveRecord.pluck.join" if receiver.name == :pluck && !receiver.block
        end
      end
      if %i[count exists? empty? any?].include?(node.name) && !node.arguments &&
          node.receiver&.slice&.match?(/\A[A-Z]\w*\.where\([\w: ,]+\)\z/)
        op = "Relation.#{node.name}"
      end
      [op || "unknown"]
    else ["unknown"]
    end
  end

  def collect(node)
    return ["unknown"] unless node
    ops = exits(node)
    node.breadth_first_search do |n|
      ops.concat(exits(n)) if Prism::ReturnNode === n && n != node
      ops << "unknown" if Prism::DefNode === n || Prism::EnsureNode === n
      false
    end
    ops
  end

  # The binding is source-pinned. Rails.public_path is Pathname when booted.
  # Both joins require unchanged Pathname dispatch and the constant must be stable.
  def classify(row)
    body = row[:node].body
    if row[:key] == ["::StoryImage",:instance,:path] &&
        row[:sha] == "e0b132c066d2f074a912feed30a249d1c49c41fabe757e179c76fe567ec58112" &&
        body.body.one? && body.body.first.receiver.slice == "CACHE_DIR" && body.body.first.name == :join
      return ["Rails.public_path.join"]
    end
    collect(body)
  end

  def metadata(root)
    data = {}
    Dir.glob("#{root}/app/**/*.rb").each do |file|
      Prism.parse_file(file).value.statements.body.each do |d|
        next unless Prism::ClassNode === d || Prism::ModuleNode === d
        next unless Prism::ConstantReadNode === d.constant_path && Prism::StatementsNode === d.body
        vis = :public
        d.body.body.each do |m|
          if Prism::CallNode === m && !m.receiver && %i[public private protected].include?(m.name)
            vis = m.arguments ? :unknown : m.name
          elsif Prism::DefNode === m && (!m.receiver || Prism::SelfNode === m.receiver) && [:private,:public].include?(vis)
            data[[file.delete_prefix("#{root}/"),m.location.start_offset]] =
              [Prism::ClassNode === d ? "class" : "module",m.receiver ? :public : vis, Prism::ClassNode === d && d.superclass&.slice == "ApplicationRecord"]
          end
        end
      end
    end
    data
  end
end

if $PROGRAM_NAME == __FILE__
  root,previous,out = ARGV
  Dir.mkdir(out)
  rows = Inventory.sources(root)
  evidence = JSON.parse(File.read("#{previous}/param/plans.json"))
  raise unless evidence.fetch("inventory").to_json == rows.map { _1.slice(:key,:path,:site,:sha,:params) }.to_json
  prior = JSON.parse(File.read("#{previous}/certificate.json")).first
  counts = rows.map { _1[:key] }.tally
  meta = Outcomes.metadata(root)
  ops = {}
  rows.each do |r|
    id = JSON.generate([*r.values_at(:key,:path,:sha,:site),0])
    next unless r[:params].empty? && counts[r[:key]] == 1 && r[:key].last != :initialize
    kind,vis,record = meta[[r[:path],r[:site][1]]]
    next unless kind
    xs = Outcomes.classify(r)
    if xs.any? { _1.start_with?("Relation.") }
      owner = r[:key].first.delete_prefix("::")
      next unless record && r[:body].start_with?("#{owner}.where(") &&
        r[:node].body.body.one? && Prism::CallNode === r[:node].body.body.first
    end
    ops[id] = [xs,kind,vis]
  end
  actual = prior.fetch("actual")
  paths = actual.map { |id,t| !t && ops[id] ? ops[id].first : [] }
  all = Outcomes::TYPES.values.flatten
  batches = [all,all-["string","integer","boolean"],%w[string integer boolean],all.grep_v(/^Relation/),[]].map.with_index do |available,i|
    delta = []
    text = actual.zip(paths).filter_map do |(id,t),xs|
      next if t || xs.empty? || !(xs-available).empty?
      result = Outcomes::TYPES.find { |_,group| (xs-group).empty? }&.first
      next unless result
      _,kind,vis = ops.fetch(id)
      owner,side,name = JSON.parse(id).first
      delta << id
      "#{kind} #{owner}\n  #{vis == :private ? 'private ' : ''}def #{side == "singleton" ? "self." : ""}#{name}: () -> #{result}\nend\n"
    end.join
    File.write("#{out}/add#{i}.rbs",text)
    parsed = RBS::Parser.parse_signature(text).last
    raise unless parsed.size == delta.size
    added = delta.zip(parsed).to_h do |id,d|
      m = d.members.first
      raise unless d.members.one? && [d.name.to_s,m.kind.to_s,m.name.to_s] == JSON.parse(id).first
      _,kind,vis = ops.fetch(id)
      raise unless (m.visibility || :public) == vis &&
        d.is_a?(kind == "class" ? RBS::AST::Declarations::Class : RBS::AST::Declarations::Module)
      mt = m.overloads.first.method_type
      raise unless m.overloads.one? && mt.type.param_to_s.empty? && !mt.block
      [id,mt.type.return_type.to_s]
    end
    p [i,added.size,added.keys.count { JSON.parse(_1)[1].start_with?("app/models/") },added.values.tally]
    combined = File.read("#{previous}/lookup/arm0.rbs") + text
    File.write("#{out}/combined#{i}.rbs",combined)
    pairs = RBS::Parser.parse_signature(combined).last.map do |d|
      m = d.members.first
      raise unless d.members.one? && m.overloads.one?
      mt = m.overloads.first.method_type
      raise unless mt.type.param_to_s.empty? && !mt.block
      [[d.name.to_s,m.kind.to_s,m.name.to_s],mt.type.return_type.to_s]
    end
    signatures = pairs.to_h
    raise unless signatures.size == pairs.size
    checked = actual.map do |id,t|
      key,_,_,_,slot = JSON.parse(id)
      value = slot.zero? ? signatures.delete(key) : nil
      raise unless value == (t || added[id])
      [id,value]
    end
    raise unless signatures.empty?
    {prior:prior,available:available,exits:paths,actual:checked}
  end
  base = batches.first
  j = base[:actual].index { _1.last == "::String" }
  bad = base[:exits].dup
  bad[j] += ["boolean"]
  cases = batches + [base.merge(exits:bad),base.merge(available:[]),base.merge(actual:base[:actual].reverse)]
  file = "#{out}/cases.json"
  File.write(file,JSON.generate(cases))
  log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",file,"outcomes")
  File.write("#{out}/audit.log",log)
  raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*5+[false]*3
  puts log.lines.last
end
