def parse(input)
  params = ActionController::Parameters.new(url:input)
  return unless params[:url]
  params[:repo] ||= {}
  params[:url].gsub!(/(.*)github\.com\//, "")
  params[:url].gsub!(/\?(.*)/, "")
  parts = params[:url].split("/")
  params[:repo][:name] = parts.pop || ""
  params[:repo][:user_name] = parts.pop || ""
end
[[nil,nil],[false,nil],["",""],["one",""],["a/b","a"],["a/b/c","b"],
 [[],NoMethodError],["abc".freeze,FrozenError]].each do |input,expected|
  got = begin
    parse(input)
  rescue NoMethodError,FrozenError => e
    e.class
  end
  raise [got,expected].inspect unless got == expected
end
p Array.method_defined?(:split)
raise unless [1,2].split("/").pop == [1,2]
