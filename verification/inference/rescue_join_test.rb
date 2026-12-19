require_relative "rescue_join"

def join(body,decl="::Record.find_by!")
  tree = Prism.parse("def refresh; #{body}; end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  calls = {}
  fn.breadth_first_search do |n|
    if Prism::CallNode === n && n.name==:find_by!
      calls[[n.location.start_offset,n.location.end_offset,"find_by!"]] = [decl,"::Record"]
    end
    false
  end
  RescueJoin.infer(fn,calls)&.first
end

src = "unless cached; store; self; end; rescue Duplicate; Record.find_by!(key: key); rescue Invalid; log; nil"
raise unless join(src)=="(self | ::Record | nil)"
raise unless join("self; rescue Invalid; raise")=="self"
raise if join(src,"::Other.find_by!")
raise if join(src+"; ensure; return invalid")
raise if join(src.sub("store","return missing if unknown"))
raise if join(src.sub("log; nil","retry"))
raise if join(src.sub("log; nil","other"))
