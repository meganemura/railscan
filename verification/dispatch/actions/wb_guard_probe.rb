require "uri"
def predicate(value)
  if value.is_a?(String)
    uri=URI.parse(value)
    uri.scheme=="http" && ["localhost"].include?(uri.hostname)
  end
rescue URI::InvalidURIError
  false
end
raise unless predicate(1).nil?
raise unless predicate(" ").equal?(false)
raise unless predicate("http://localhost").equal?(true)
raise unless predicate("https://localhost").equal?(false)
raise unless [1,2].any? { :other }==true
# A truthy condition need not itself be boolean.
def guard(value)
  return false if value
  true
end
raise unless guard(:other)==false
raise unless guard(nil)==true
