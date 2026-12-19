CASES = {
  'return render plain: "ok"' => "::String",
  'render plain: "ok" and return' => "nil",
  'redirect_to "/local" and return' => "nil",
  'redirect_back fallback_location: "/fallback"' => "::Integer",
  'redirect_back_or_to "/fallback"' => "::Integer",
  'return head :ok'  => "true",
  'return redirect_to "/local"' => "::Integer",
  'return render plain: "ok" if @flag; head :ok' => "::String | true",
  'render plain: "ok" and return if @flag; redirect_to "/local"' => "::Integer | nil",
  'begin; raise ArgumentError if @flag; head :ok; rescue ArgumentError; render plain: "ok"; end' => "::String | true",
  'begin; return head :ok; ensure; nil; end' => "true",
  'begin; raise; ensure; return nil; end' => "nil",
  'return if @flag; redirect_to "/local"' => "::Integer | nil",
  'render plain: "ok"; raise if @flag' => "nil",
  'head :ok or return nil' => "true"
}.freeze
if $PROGRAM_NAME == __FILE__
  methods = CASES.keys.each_with_index.map { |src,i| "  def sample#{i}; #{src}; end\n" }
  File.write(ARGV.fetch(0),"class ActionExitProbeController < ActionController::Base\n"+methods.join+"end\n",mode:"wx")
end
