require "action_controller"
require "tempfile"
Tempfile.create do |f|
  upload=ActionDispatch::Http::UploadedFile.new(tempfile:f)
  inputs=[nil,"3",3,3.5,Float::INFINITY,true,false,[],{},upload]
  results=inputs.map do |v|
    ActionController::Parameters.new(page:v)[:page].to_i.class
  rescue NoMethodError,FloatDomainError => e
    e.class
  end
  raise unless results==[Integer]*4+[FloatDomainError]+[NoMethodError]*5
  injected=Object.new
  def injected.to_i = "unexpected"
  raise unless ActionController::Parameters.new(page:injected)[:page].to_i=="unexpected"
  p results.tally
end
