# frozen_string_literal: true
require_relative "erb_keywords"
require "rbs"
require "fileutils"
require "digest"
require "json"

module ForwardedKeys
  module_function
  def absences(fn,keys)
    rest = fn.parameters.keyword_rest.name
    nodes = FormFlow.nodes(fn.body)
    splats = nodes.grep(Prism::AssocSplatNode).map(&:value)
    uses = nodes.select { _1.respond_to?(:name) && _1.name==rest }
    missing = []
    uses.each do |use|
      return unless Prism::LocalVariableReadNode === use
      next if splats.include?(use)
      call = nodes.grep(Prism::CallNode).find { _1.receiver==use }
      return unless call && call.name==:delete && !call.block && call.arguments&.arguments&.one?
      key = call.arguments.arguments.first
      return unless Prism::SymbolNode === key && !keys.include?(key.unescaped)
      missing << [key.unescaped,call.location.start_offset,"nil"]
    end
    missing
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  texts = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  ENV["PROBE_READS"]="1"
  entries = ErbKeywords.collect(texts)
  entries.group_by { _1[:key].last }.each do |name,rows|
    next unless rows.size==2 && rows.any? { _1[:key].first==FormFlow::BUILDER }
    rows.each do |row|
      key = row[:key]
      prior = d["evidence"].find { _1["key"]==key } or next
      next unless prior["after"].include?("**untyped ")
      keys = row[:sites].flat_map { _1[:keys].keys }.uniq
      FormFlow.definitions(Prism.parse(texts.fetch(row[:path])).value.statements) do |owner,fn|
        next unless owner==key.first && fn.name.to_s==name
        absent = ForwardedKeys.absences(fn,keys) or next
        file = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
        sig = File.read(File.join(root,file))
        before = prior["after"]
        raise unless sig.lines.map(&:chomp).include?(before)
        after = before.sub("**untyped ","**#{row[:type]} ") unless ENV["ONLY_DEFAULT"]
        after ||= before
        fn.parameters.keywords.each do |k|
          next unless Prism::OptionalKeywordParameterNode === k && Prism::NilNode === k.value && !keys.include?(k.name.to_s)
          after = after.sub("#{k.name}: untyped","#{k.name}: nil")
        end
        next if after==before
        puts after
        sig = sig.sub(before){ after }
        RBS::Parser.parse_signature(sig)
        FileUtils.mkdir_p(File.dirname(File.join(out,file)))
        File.write(File.join(out,file),sig)
        d["evidence"].delete(prior)
        d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
          "origin"=>{prior:,row:,absent:,keys:,assumes:"Ordinary template and builder; only scanned direct calls. Rest union describes supplied values only, not deleted values. Revoke on new caller, forwarding, key set, default, mutation or dispatch changes."}}
      end
    end
  end
  File.write(out+".json",JSON.generate(d))
end
