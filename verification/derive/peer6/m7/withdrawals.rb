require "csv"
require "json"
require "digest"

# Byte-exact identity includes the input snapshot, ordinal and all fields.
# Witness files are inert JSON reports supplied by trusted replay producers.
module Withdrawals
  module_function
  def classify(path,column,evidence)
    hash=Digest::SHA256.file(path).hexdigest
    table=CSV.read(path,headers:true,col_sep:"\t")
    raise "columns" unless table.headers.uniq==table.headers && table.headers.include?(column)
    table.each_with_index.map do |row,i|
      key=Digest::SHA256.hexdigest(JSON.generate([hash,i,row.to_h]))
      prior=row.fetch(column)
      record=evidence[key]
      state="pending"
      reason="missing evidence"
      if record
        raise "stale type" unless record.fetch("prior")==prior
        if record.key?("witness")
          w=record.fetch("witness")
          raise "missing replay identity" unless w.fetch("sha256").match?(/\A[0-9a-f]{64}\z/) && !w.fetch("case").empty?
          # Only disjoint concrete JSON primitives. A successful check
          # against one example cannot prove a type.
          value=w.fetch("normal")
          allowed={"::String"=>String,"::Integer"=>Integer,"bool"=>[TrueClass,FalseClass],"nil"=>NilClass}
          tags=prior.split(" | ",-1)
          if !tags.empty? && tags.all?{|t|allowed.key?(t)} && allowed.values.flatten.include?(value.class) &&
              tags.none?{|t|Array(allowed[t]).include?(value.class)}
            state="contradicted"
            reason=w
          else
            reason="unsupported type or consistent observation"
          end
        elsif record.key?("missing")
          missing=record.fetch("missing")
          raise "unknown obligation" unless %w[name_coverage interpolation_effects cache_hits write_frame branch_coverage annotation_independence].include?(missing)
          state="unproven"
          reason=missing
        end
      end
      {index:i,key:key,prior:prior,state:state,reason:reason}
    end
  end
end

if __FILE__==$PROGRAM_NAME
  path,column,evidence=ARGV
  puts JSON.generate(Withdrawals.classify(path,column,JSON.parse(File.read(evidence))))
end
