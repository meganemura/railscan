# frozen_string_literal: true
require "csv"
require "json"
require "digest"

# Triage only. Never used by the generator or as a proof.
RULES = {
  /Standard Module attribute writer/i => ["reflect facts signatures", "native writer identity", "owner,original_name,source,parameters,no ISeq"],
  /caller|calls|dispatch|forward|delegate|host|entry|entries|overrid|includer|Concern/i => ["reflect parameters project", "join all targets and actuals", "ancestor chain,visibility,owner,arity,hosts"],
  /write|ivar|initializ|storag|reader|assignment|callback|factory/i => ["reflect assigned nil_reads", "join initial nil and reaching writes", "writer owners,callback order,constructors"],
  /param[s ]|permit|request|route|cookie|jar|verifier|HTTP/i => ["reflect contracts signatures", "instantiate request or response contract", "route,parser,controller owner,jar options"],
  /template|builder|render|tag_|capture|helper/i => ["templates view_variables signatures", "bind render locals and capture result", "view context,helper chain,template paths"],
  /relation|scope|ActiveRecord|query|pluck|affected row|update_all|sqlite|association|column|pick |find_by/i => ["reflect contracts results", "instantiate query result and nullability", "adapter,schema,association,scope owner,async mode"],
  /transaction|rollback|raise|rescue|exception/i => ["results guards", "join normal exits and caught exceptions", "exception hierarchy,transaction owner"],
  /map|each|yield|block|splat|tuple|array/i => ["outline parameters results", "bind block and tuple components", "callee owner,parameters,yield contract"],
  /guard|bool|nil|short.circuit|predicate|branch/i => ["guards guarded results", "narrow arms and join normal exits", "predicate owner,class chain"],
  /declaration|redirect|controller|Rails|standard|contract|ordinary|axiom/i => ["contracts signatures results", "check dispatch against API contract", "gem version,body digest,method owner"],
  /constant|literal|lexical/i => ["outline results", "resolve literal in lexical scope", "constant owner,source"]
}.freeze

def conditions(o)
  case o
  when Hash
    o.flat_map do |k,v|
      %w[assumes assumptions premises rule axiom].include?(k) ? Array(v).map(&:to_s) : conditions(v)
    end
  when Array then o.flat_map { conditions(_1) }
  else []
  end
end

data = JSON.parse(File.read(ARGV.fetch(0)))
boot, header, *slots = CSV.read(File.join(__dir__,"research/wb_slots.tsv"), quote_char: nil,col_sep: "\t")
raise unless boot.last == data.fetch("boot") && header[5] == "premise"
index = data.fetch("evidence").to_h { |e| ["P"+Digest::SHA256.hexdigest(JSON.generate(e))[0,16],e] }
csv = CSV.new($stdout,col_sep: "\t")
csv << %w[premise slots gains conditions files rule boot outside_lib]
slots.group_by { _1[5] }.sort.each do |id, rows|
  e = index.fetch(id)
  raise unless e.fetch("boot") == boot.last
  o = e.fetch("origin")
  terms = conditions(o).uniq
  terms << "transaction rollback or normal block result" if o == "rollback_probe"
  terms << "controller declaration and dispatch" if Hash === o && o.key?("observation")
  terms << "review #{o.keys.join(',')}" if terms.empty?
  s = terms.join(" / ").gsub(/\s+/, " ")
  actions = RULES.filter_map { |re,a| a if re.match?(s) }
  if actions.first == RULES.values.first
    actions = actions.take(1)
    outside = "MRI accessor semantics; unchanged boot"
  else
    actions << ["outline results","trace normal expression and dependencies","source and owner"]
    outside = ["stable runtime and API behavior"]
    outside << "entry/write closure" if /closed|caller|external|reflect|all calls|no additional|only|mutation|override|all .*write/i.match?(s)
    outside << "input domain" if /request|jar|HTTP|parser|fixture|inputs?|validated|JSON/i.match?(s)
    outside << "manual review" if s.start_with?("review ")
    outside = outside.join("; ")
  end
  csv << [id,rows.map { _1[4] }.join(","),rows.count { _1[7]=="gain" },s,*actions.transpose.map { _1.uniq.join("; ") },outside]
end
