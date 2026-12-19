# frozen_string_literal: true
# Isolated Rails example, no HTTP request or application database.
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:folders)
ActiveRecord::Base.connection.create_table(:cards) { |t| t.integer :folder_id }
class Folder < ActiveRecord::Base
  has_many :cards
end
class Card < ActiveRecord::Base
  def place(index,tail:[]) = [index,tail.size]
end
class PlacementsController < ActionController::Base
  def create
    first,*tail = Folder.find(params[:folder_id]).cards.find(Array(params[:id]))
    first.place(params[:position].to_i,tail:tail)
  end
end
routes = ActionDispatch::Routing::RouteSet.new
routes.draw do
  resources :folders do
    resources :placements, only: :create
  end
end
f = Folder.create!
cards = Array.new(2) { f.cards.create! }
path = routes.recognize_path("/folders/#{f.id}/placements",method: :post)
raise if path.key?(:id)
[{}, {id:[]}, {id:cards.first.id}, {id:cards.map(&:id)}].each_with_index do |params,i|
  controller = PlacementsController.new
  controller.params = ActionController::Parameters.new(path.merge(params).merge(position:"1"))
  begin
    value = controller.create
    raise unless i>=2 && value==[1,i-2]
    p [i,value]
  rescue NoMethodError => e
    raise unless i<2 && e.name==:place && e.receiver.nil?
    p [i,:nil_head]
  end
end
