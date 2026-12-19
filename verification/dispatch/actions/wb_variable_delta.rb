require "json"
# Normalize only the numeric suffix on T(n) for matching block diagnostics.
# This tests the exported payloads, not semantic identity of inference variables.
def normalized(entries)
  ids={}
  entries.map do |(path,diag),count|
    raise unless diag.fetch("code")=="Ruby::BlockTypeMismatch"
    raise unless diag.fetch("message").match?(/T\(\d+\)/)
    out=diag.dup
    %w[message header].each do |key|
      next unless out.key?(key)
      out[key]=out[key].gsub(/T\(\d+\)/){|id|ids[[path,id]]||="T(#{ids.size})"}
    end
    [[path,out],count]
  end
end
if $PROGRAM_NAME==__FILE__
  ARGV.each do |path|
    d=JSON.parse(File.read(path))
    added,removed=d.fetch("errors_added"),d.fetch("errors_removed")
    raise unless normalized(added)==normalized(removed)
    puts [path,added.sum(&:last),removed.sum(&:last)].inspect
  end
end
