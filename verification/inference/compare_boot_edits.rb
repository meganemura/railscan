# frozen_string_literal: true
require "rbs"
require "json"

# Read-only. Never merge signatures or treat syntactic compatibility as proof.
module CompareBootEdits
  module_function

  def slots(signature)
    m = RBS::Parser.parse_method_type(signature)
    fn = m.type
    raise "unknown function shape" unless RBS::Types::Function === fn
    values = {"return"=>fn.return_type.to_s,"block"=>m.block&.location&.source,"binders"=>m.type_params.map(&:to_s)}
    %i[required_positionals optional_positionals trailing_positionals required_keywords optional_keywords].each do |part|
      params = fn.public_send(part)
      pairs = params.is_a?(Hash) ? params.to_a : params.each_with_index.map { |v,i| [i,v] }
      pairs.each { |i,v| values["#{part}.#{i}"] = [v.name&.to_s,v.type.to_s] }
    end
    %i[rest_positionals rest_keywords].each { |part| values[part.to_s] = fn.public_send(part)&.location&.source }
    values
  end

  def compare(left,right)
    raise "different boots" unless left.fetch("boot") == right.fetch("boot") && left["boot"].to_s.match?(/\A[a-f0-9]{64}\z/)
    a,b = [left,right].map do |data|
      rows = data.fetch("rows")
      index = rows.to_h { |r| [r.fetch("key"),r] }
      raise "duplicate method" unless index.size == rows.size
      index
    end
    (a.keys | b.keys).sort.map do |key|
      x,y = a[key],b[key]
      next({key:,state:x ? "left_only" : "right_only"}) unless x && y
      raise "different baseline #{key}" unless x.fetch("before") == y.fetch("before")
      base,u,v = [x["before"],x.fetch("after"),y.fetch("after")].map { slots(_1) }
      changes = (base.keys | u.keys | v.keys).filter_map do |slot|
        old,l,r = [base,u,v].map { _1[slot] }
        next if old == l && old == r
        state = if l == r then "identical"
                elsif l == old then "right_only"
                elsif r == old then "left_only"
                else "conflict"
                end
        {slot:,state:,old:,l:,r:}
      end
      state = if changes.any? { _1[:state]=="conflict" } then "conflict"
              elsif u == v && x["after"] == y["after"] then "identical"
              else "review"
              end
      {key:,state:,changes:}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  rows = CompareBootEdits.compare(*ARGV.take(2).map { JSON.parse(File.read(_1)) })
  File.write(ARGV.fetch(2),JSON.pretty_generate(rows))
  p rows.map { _1[:state] }.tally
end
