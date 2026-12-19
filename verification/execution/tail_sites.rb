require_relative "gem_terminal"

module TailSites
  def self.extract(d,kind,sha)
    raw = Ripper.sexp(d.slice)
    case raw
    in [:program,[[:def,_,_,[:bodystmt,list,nil,nil,nil]]]]
    in [:program,[[:defs,_,_,_,_,[:bodystmt,list,nil,nil,nil]]]]
    else return
    end
    list = list.reject { |x| x == [:void_stmt] }
    last = list.last
    ir = Lower.new(sha).expr(d.body)
    op,arg,children = ir[:node].fetch_values(:op,:arg,:xs)
    return unless op == "seq" && arg.empty? && children.length == list.size && !list.empty?
    terminal = children.last.fetch(:node)
    tag,key,parts = terminal.fetch_values(:op,:arg,:xs)
    case kind
    when "LocalVariableRead"
      return unless last == [:var_ref, last[1]] && last[1][0] == :@ident && last[1][1] == key &&
        tag == "get" && parts.empty?
    when "If"
      return unless last.first == :if && tag == "if" && parts.size == 3
    when "Return"
      return unless [:return,:return0].include?(last.first) && tag == "return" && parts.one?
    when "Call"
      called = last.first == :method_add_arg ? last[1] : last
      selector = case called.first
                 when :vcall,:fcall then called[1][1]
                 when :call then called[3][1]
                 when :binary then called[2].to_s
                 end
      return unless tag == "call" && !parts.empty? && selector && key.split(":")[-2] == selector
    else return
    end
    {prefix:children.length-1,kind:,ir:}
  rescue Lower::Unsupported
    nil
  end
end
