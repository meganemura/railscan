out,base=ARGV
src=File.read("#{base}/parameters.rbs")
raise unless src.sub!(/^  def `\[\]`: .*$/, "  def `[]`: (::Symbol) -> ::request_value | (untyped) -> untyped")
File.write("#{out}/sig/sigfactory/action_controller/parameters.rbs",src)
