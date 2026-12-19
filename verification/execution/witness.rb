require "ripper"
require_relative "lower"

class Witness
  class Unsupported < StandardError; end

  def initialize(text, sha, start)
    @sha = sha
    @index = 0
    @lines = [start]
    text.each_line { |line| @lines << @lines.last + line.bytesize }
    @tokens = Ripper.lex(text)
    @tree = Ripper.sexp(text)
  end

  def body(name)
    case @tree
    in [:program, [[:def, [:@ident, ^name, _], params, [:bodystmt, list, nil, nil, nil]]]]
      params = params[1] if params.first == :paren
      case params
      in [:params, required, nil, nil, nil, nil, nil, nil]
        raise Unsupported unless Array(required).all? { |t| t.first == :@ident }
      else raise Unsupported
      end
      list = list.reject { |s| s == [:void_stmt] }
      return {pair: {first: term(list.first).first, last: term(list.last).first}} if list.size == 2
      raise Unsupported unless list.size == 1
      {group: {term: term(list.first).first}}
    else raise Unsupported
    end
  end

  def offset(token)
    line, col = token.last
    @lines.fetch(line - 1) + col
  end

  def send_node(receiver, start, safe, token)
    last = offset(token) + token[1].bytesize
    site = [@sha, start, last, token[1], @index].join(":")
    @index += 1
    [{message: {safe:, site:, receiver:}}, start]
  end

  def term(node)
    case node
    in [:var_ref, [kind, key, _] => token]
      value = case kind
              when :@ident then {variable: {key:}}
              when :@ivar then {field: {key:}}
              when :@kw
                {"self"=>"selfRef", "nil"=>"nilLit", "true"=>{truth: {value: true}},
                 "false"=>{truth: {value: false}}}.fetch(key) { raise Unsupported }
              else raise Unsupported
              end
      [value, offset(token)]
    in [:assign, [:var_field, [:@ivar | :@ident => kind, key, _] => token], rhs]
      [{assign: {fieldWrite: kind == :@ivar, key:, rhs: term(rhs).first}}, offset(token)]
    in [:opassign, [:var_field, [:@ivar => kind, key, _] => token], [:@op, "||=" | "&&=" => op, _], rhs]
      left = {field: {key:}}
      right = {assign: {fieldWrite: true, key:, rhs: term(rhs).first}}
      [{short: {stop: op == "||=", left:, right:}}, offset(token)]
    in [:method_add_arg, [:fcall, [:@ident, _, _] => tok], [:arg_paren, [:args_add_block, [arg], false]]]
      start = offset(tok)
      idx = @tokens.index { |pos,| pos == tok.last }
      raise Unsupported unless idx && @tokens[idx+1]&.at(1) == :on_lparen
      ending = @tokens.drop(idx+2).find { |_,kind| [:on_lparen,:on_rparen].include?(kind) }
      raise Unsupported unless ending && ending[1] == :on_rparen
      site = [@sha,start,offset([ending.first])+1,tok[1],@index].join(":")
      @index += 1
      [{one: {site:, arg: term(arg).first}},start]
    in [:string_literal, [:string_content, [:string_embexpr, [a]], [:@tstring_content, mid, pos], [:string_embexpr, [b]]]]
      raise Unsupported if mid.include?(92.chr) || !mid.ascii_only?
      idx = @tokens.index { |at,| at == pos }
      opening = @tokens.take(idx).reverse.find { |_,kind| [:on_tstring_beg,:on_tstring_end].include?(kind) }
      ending = @tokens.drop(idx).find { |_,kind| [:on_tstring_beg,:on_tstring_end].include?(kind) }
      raise Unsupported unless opening && ending && opening[1,2] == [:on_tstring_beg,'"'] && ending[1,2] == [:on_tstring_end,'"']
      start = offset([opening.first])
      site = [@sha,start,offset([ending.first])+1,"to_s",@index].join(":")
      @index += 1
      first = {group: {term: term(a).first}}
      last = {group: {term: term(b).first}}
      [{interpolate: {site:,first:,middle: {text: {value: mid}},last:}}, start]
    in [:vcall, [:@ident, _, _] => token]
      send_node("selfRef", offset(token), false, token)
    in [:call, rec, [_, "." | "&." => op, _], [:@ident, _, _] => token]
      receiver, start = term(rec)
      send_node(receiver, start, op == "&.", token)
    in [:binary, l, :"&&" | :"||" => op, r]
      left, start = term(l)
      [{short: {stop: op == :"||", left:, right: term(r).first}}, start]
    in [:ifop, t, a, b]
      test, start = term(t)
      yes = {group: {term: term(a).first}}
      no = {group: {term: term(b).first}}
      [{choose: {test:, yes:, no:}}, start]
    else raise Unsupported
    end
  end

  def self.pair(d, sha)
    src = new(d.slice, sha, d.location.start_offset).body(d.name.to_s)
    {src:, ir: Lower.new(sha).expr(d.body)}
  end
end
