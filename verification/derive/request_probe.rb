# frozen_string_literal: true
# Isolated synthetic requests, never route traffic to an application.
require "action_controller/railtie"
require "rack/mock"
require "json"
class EntryProfilesController < ActionController::Base
  before_action :prime, only: :memo
  def probe
    v = case params[:choice]
        when "hash" then params.expect(item: [:title])
        when "scalar" then params.expect(:item)
        when "permit" then params.require(:item).permit(:title, nil)
        when "merge" then params.require(:item).permit(:title).merge(flag: true)
        when "write"
          result = params.require(:item).permit(:title)
          result[:title] = false
          result
        end
    render plain: v.class.name
  rescue ActionController::ParameterMissing => e
    render plain: e.class.name, status: 400
  rescue NoMethodError => e
    raise unless e.name == :permit
    render plain: e.class.name, status: 422
  end
  def memo
    render plain: stored.class.name
  end
  private
  def prime
    @stored = "previous" if params[:prior]
  end
  def stored
    @stored ||= params.permit(:id)
  end
end
routes = ActionDispatch::Routing::RouteSet.new
routes.draw do
  get "/probe/:choice", to: "entry_profiles#probe"
  get "/memo/:id", to: "entry_profiles#memo"
end
type = "ActionController::Parameters"
cases = %w[hash permit merge write].map { ["/probe/#{_1}?item[title]=T",200,type] }
cases += [["/probe/hash?item=x",400,"ActionController::ParameterMissing"],
  ["/probe/hash?item[][title]=T",400,"ActionController::ParameterMissing"],
  ["/probe/scalar?item=x",200,"String"],["/probe/permit?item=x",422,"NoMethodError"],
  ["/memo/5",200,type],["/memo/5?prior=yes",200,"String"]]
cases.each do |url,status,expected|
  res = Rack::MockRequest.new(routes).get(url)
  p [url,res.status,res.body]
  raise unless [res.status,res.body] == [status,expected]
end
