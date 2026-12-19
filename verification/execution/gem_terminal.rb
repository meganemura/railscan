require_relative "gem_sites"

# This checker starts after parameter binding. Reconstruct an independent
# IR from Ripper tokens, using the same byte-coordinate convention.
class GemTerminal < Witness
  def node(op,arg="",*xs)
    {node:{op:,arg:,xs:}}
  end

  def label(start,stop,name)
    key = [@sha,start,stop,name,@index].join(":")
    @index += 1
    key
  end

  def closing(tok)
    idx = @tokens.index { |pos,| pos == tok.last }
    raise Unsupported unless idx && @tokens[idx+1]&.at(1) == :on_lparen
    depth = 0
    @tokens.drop(idx+1).each do |pos,kind,|
      depth += 1 if kind == :on_lparen
      depth -= 1 if kind == :on_rparen
      return offset([pos])+1 if depth.zero?
    end
    raise Unsupported
  end

  def atom(ast)
    case ast
    in [:var_ref,[kind,value,_] => tok]
      start = offset(tok)
      stop = start + value.bytesize
      term = case kind
             when :@const then node("constant",label(start,stop,value))
             when :@ident then node("get",value)
             when :@ivar then node("field",value)
             when :@kw
               raise Unsupported unless %w[self nil true false].include?(value)
               node(value)
             else raise Unsupported
             end
      [term,start,stop]
    in [:binary,left, :<<, [:var_ref, [:@ident,_,_]] => right]
      recv,start, = atom(left)
      arg,_,stop = atom(right)
      [node("call",label(start,stop,"<<"),recv,arg),start,stop]
    else
      args = nil
      if ast.first == :method_add_arg
        case ast
        in [:method_add_arg,called,[:arg_paren,[:args_add_block,list,false]]]
          args = list
          ast = called
        else raise Unsupported
        end
      end
      case ast
      in [:vcall | :fcall, [:@ident,_,_] => tok]
        recv = node("self")
        start = offset(tok)
      in [:call,left, [:@period,".",_], [:@ident,_,_] => tok]
        recv,start, = atom(left)
      else raise Unsupported
      end
      stop = args ? closing(tok) : offset(tok)+tok[1].bytesize
      key = label(start,stop,tok[1])
      [node("call",key,recv,*Array(args).map { |x| atom(x).first }),start,stop]
    end
  end

  def evidence(name)
    case @tree
    in [:program,[[:def,[_,^name,_],_,body]]]
    in [:program,[[:defs,[:var_ref,[:@kw,"self",_]],_,[_,^name,_],_,body]]]
    else raise Unsupported
    end
    case body
    in [:bodystmt,list,nil,nil,nil]
      terms = list.reject { |x| x == [:void_stmt] }
      return node("nil") if terms.empty?
      raise Unsupported unless terms.one?
      node("seq","",atom(terms.first).first)
    else raise Unsupported
    end
  end

  def self.verify(pairs)
    data = pairs.map { |p| JSON.generate(p)+"\n" }.join
    out,status = Open3.capture2("lean","--run","GemTerminal.lean",stdin_data:data)
    raise out unless status.success?
    checks = out.lines.grep(/^(true|false)$/).map(&:chomp)
    raise "incomplete verdicts" unless checks.size == pairs.size
    checks.map { |x| x == "true" }
  end
end
