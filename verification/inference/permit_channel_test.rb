# frozen_string_literal: true
require_relative "permit_channel"
require "minitest/autorun"

class PermitChannelTest < Minitest::Test
  MODEL = "class Bucket; def initialize(p,u); @term=p[:term]; end; end"
  CLIENT = <<~APP
    class Handler
      def first = Bucket.new(filtered,nil)
      def second = Bucket.new({size: 1},nil)
      def filtered = params.permit(:term, :size)
    end
  APP
  def derive(client = CLIENT, model: MODEL, closed: true, dispatch: ->(*) { true })
    api = {source:"fixture",table:["String"],scalar:"type scalar_parameter = ::String"}
    PermitChannel.derive(model,client,api,"fixture",closed:,dispatch:)
  end

  def test_join
    plan = PermitChannel.plan(MODEL,CLIENT)
    assert_equal :open, plan[:status]
    refute plan.key?(:type)
    assert_equal 5, plan[:obligations].size
    proof = derive
    assert_equal :conditional, proof[:status]
    assert_equal :@term, proof[:field]
    assert_equal ["::ActionController::scalar_parameter?","nil"],proof[:edges].map { _1[:value] }
    assert_equal proof[:type], derive(CLIENT.sub("new(filtered","new(params.permit(:term)") )[:type]
  end

  def test_withdrawal
    assert_nil derive(closed:false)
    assert_nil derive(model:MODEL.sub("; end;", "; @term, extra = u; end;"))
    assert_nil derive(CLIENT.sub("Bucket.new({size: 1}", "::Bucket.new(params"))
    assert_nil derive(dispatch:->(_,t) { !t.end_with?("#params") })
    assert_nil derive(model:MODEL.sub("; end;", "; @term = u; end;"))
    assert_nil derive(CLIENT.sub("filtered,nil","params,nil"))
    assert_nil derive(CLIENT.sub("size: 1","term: 1"))
    assert_nil derive(CLIENT.sub(":term, :size",":size"))
    assert_nil derive(CLIENT.sub(":term, :size","term: []"))
    assert_nil derive(CLIENT.sub("size: 1","**extra"))
  end
end

class PermitSiteTest < Minitest::Test
  MODEL = "class Filter; def initialize(values); @tag = values[:tag]; end; def pack = {t: @tag}; end"
  CLIENT = <<~APP
    class Reports
      def tag = Filter.new(params.permit(:tag)).pack[:t]
      def blank = Filter.new({size: 1}).pack[:t]
      def open(raw) = Filter.new(raw).pack[:t]
    end
  APP
  def project(client=CLIENT,model:MODEL,fresh:true,dispatch:->(*) { true })
    api = {source:"fixture",table:["String"],scalar:"type scalar_parameter = ::String"}
    PermitChannel.projections(model,client,api,"fixture",fresh:,dispatch:)
  end

  def test_local_only
    assert_equal({tag:"::ActionController::scalar_parameter?",blank:"nil"},project.to_h { [_1[:method],_1[:type]] })
    assert_nil project(fresh:false)
    assert_empty project(dispatch:->(_,target) { !target.end_with?("#pack") })
    assert_empty project(model:MODEL.sub("def pack", "def reset; @tag = false; end; def pack"))
    assert_empty project(CLIENT.gsub("pack[:t]", "pack[:u]"))
    assert_equal [:blank],project(CLIENT.sub("params.permit(:tag)","params")).map { _1[:method] }
  end

  def test_copy_chain_and_kills
    body = "a = Filter.new(params.permit(:tag)); b = a; b.pack[:t]"
    client = "class Reports; def example(raw); #{body}; end; end"
    proof = project(client)
    assert_equal 2, proof.fetch(0).fetch(:copies).size
    assert_empty project(client.sub("b = a", "b = raw"))
    assert_empty project(client.sub("b = a", "b = a; b = Filter.new(raw)"))
    assert_empty project(client.sub("b = a", "b = a; mutate(b)"))
    assert_empty project(client.sub("b = a", "b = a if raw"))
  end

  def test_all_arms_required
    pick = "if flag; Filter.new(params.permit(:tag)); else; Filter.new({size: 1}); end"
    client = "class Reports; def example(flag); a = #{pick}; a.pack[:t]; end; end"
    proof = project(client).fetch(0)
    assert_equal "::ActionController::scalar_parameter?", proof[:type]
    assert_equal ["::ActionController::scalar_parameter?","nil"],proof[:paths].map { _1[:type] }
    assert_equal 2, proof[:sites].uniq.size
    assert_empty project(client.sub("{size: 1}", "flag"))
    assert_empty project(client.sub("else; Filter.new({size: 1});", ""))
    assert_empty project(client.sub("if flag", "if decide(flag)"))
    assert_empty project(client,dispatch:->(node,_) { node.message_loc.start_offset != proof[:sites].last })
  end

  def test_guard_paths
    client = "class Reports; def example(flag); return nil unless flag; Filter.new(params.permit(:tag)).pack[:t]; end; end"
    hit = project(client).fetch(0)
    assert_equal "nil",hit[:exits].first[:normal]
    raised = client.sub("return nil", 'raise "invalid"')
    assert_equal "::Kernel#raise",project(raised).first[:exits].first[:exception]
    assert_empty project(raised,dispatch:->(_,target) { target != "::Kernel#raise" })
    assert_empty project(client.sub("return nil","return flag"))
    assert_empty project(raised.sub("; end; end", "; rescue; flag; end; end"))
    assert_empty project(client.sub("return nil unless flag","if flag; return nil; else; return flag; end"))
  end

  def test_model_dispatch_chain
    client = "class Reports; def example = Filter.new(params.permit(:tag)).outer; end"
    method = Prism.parse(client).value.statements.body.first.body.body.first
    read = method.body.body.first
    model = MODEL.sub("def pack", "def outer = inner; def inner = pack[:t]; def pack")
    route = PermitChannel.reader(model,read,->(*) { true })
    assert_equal %w[::Filter#outer ::Filter#inner ::Filter#pack],route[3].map(&:last)
    assert_nil PermitChannel.reader(model,read,nil)
    assert_nil PermitChannel.reader(model,read,->(_,target) { target != "::Filter#inner" })
    assert_nil PermitChannel.reader(model.sub("pack[:t]","outer"),read,->(*) { true })
    assert_nil PermitChannel.reader(model.sub("pack[:t]","other.pack[:t]"),read,->(*) { true })
  end

  def test_reachable_normal_leaves
    client = "class Reports; def example = Filter.new(params.permit(:tag)).outer; end"
    read = Prism.parse(client).value.statements.body.first.body.body.first.body.body.first
    model = MODEL.sub("def pack", "def outer = inner; def inner; if @tag; outer; else; pack[:t]; end; end; def pack")
    visit = ->(src) { PermitChannel.reader(src,read,->(*) { true }) }
    assert_equal :@tag,visit.call(model)[1][1]
    assert_nil visit.call(model.sub("pack[:t]","outer"))
    assert_nil visit.call(model.sub("pack[:t]","unknown"))
    assert_nil visit.call(model.sub("outer; else", "pack[:u]; else").sub("{t: @tag}", "{t: @tag, u: @other}"))
    assert_nil visit.call(model.sub("if @tag", "if mutate"))
    assert_nil visit.call(model.sub("else; pack[:t]; ", ""))
  end

  def test_block_input_is_bound_for_every_element
    client = "class Reports; def f(raw); [params.permit(:tag), {n: 1}].map { |x| Filter.new(x).pack[:t] }; end; end"
    proof = project(client).fetch(0)
    assert_equal "::Array[::ActionController::scalar_parameter?]",proof.fetch(:type)
    assert_equal 2, proof.dig(:map,:origins).size
    assert_empty project(client.sub("{n: 1}","raw"))
    assert_empty project(client.sub("{n: 1}","*raw"))
    assert_empty project(client.sub("new(x)","new(raw)"))
    assert_empty project(client.sub("|x|", "|x| x = raw;"))
    assert_empty project(client,dispatch:->(_,target) { target != "::Array#map" })
  end

  def test_yield_is_bound_to_the_specific_block
    client = <<~APP
      class Reports
        def walk
          [params.permit(:tag), {size: 1}].map { |x| yield x }
        end
        def tags = walk { |row| Filter.new(row).pack[:t] }
      end
    APP
    proof = project(client).fetch(0)
    assert_equal "::Reports#walk",proof.dig(:map,:via,:target)
    assert_equal "::Array[::ActionController::scalar_parameter?]",proof[:type]
    assert_empty project(client.sub("yield x","yield nil"))
    assert_empty project(client.sub("yield x","yield x, x"))
    assert_empty project(client.sub("yield x","yield x; x"))
    assert_empty project(client,dispatch:->(_,target) { target != "::Reports#walk" })
  end

  def test_block_break_withdraws_global_contract
    helper = "def walk; [params.permit(:tag)].map { |x| yield x }; end"
    base = "class Reports; #{helper}; def tags = walk { |row| Filter.new(row).pack[:t] }; end"
    infer = lambda do |text,closed|
      site = project(text).first
      PermitChannel.yielding_contract(site,text,dispatch:->(*) { true },closed:)
    end
    assert_equal "[T] () ?{ (::ActionController::Parameters) -> T } -> ::Array[T]",infer.call(base,true)[:method]
    assert_nil infer.call(base,false)
    changed = base.sub(/; end\z/, "; def stop = walk { |x| break :halt }; end")
    assert_nil infer.call(changed,true)
    assert_equal [:tags],project(changed).map { _1[:method] }
    object = Class.new { def walk = [1].map { |x| yield x } }.new
    assert_equal :halt, object.walk { break :halt }
  end

  def test_private_argument_requires_all_inputs
    client = <<~APP
      class Reports
        def one = lookup(params.permit(:tag))
        def two = lookup({size: 1})
        private
        def lookup(data) = Filter.new(data).pack[:t]
      end
    APP
    infer = lambda do |text|
      api = {source:"fixture",table:["String"],scalar:"type scalar_parameter = ::String"}
      PermitChannel.projections(MODEL,text,api,"fixture",fresh:true,dispatch:->(*) { true },closed_private:[:lookup])
    end
    assert_empty project(client)
    proof = infer.call(client).fetch(0)
    assert_equal "::ActionController::Parameters | ::Hash[::Symbol, ::Integer]",proof.dig(:formal,:input)
    assert_equal 2,proof.dig(:formal,:callers).size
    assert_equal({one:"::ActionController::scalar_parameter?",two:"nil"},PermitChannel.return_edges(proof,client).to_h { [_1[:method],_1[:type]] })
    assert_empty PermitChannel.return_edges(proof,client+"\n")
    assert_empty PermitChannel.return_edges(proof.merge(paths:proof[:paths].reverse),client)
    assert_empty infer.call(client.sub("{size: 1}", "params"))
    assert_empty infer.call(client.sub("private","def three(raw) = lookup(raw)\n  private"))
  end
end
