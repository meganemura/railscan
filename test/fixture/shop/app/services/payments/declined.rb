# frozen_string_literal: true

# A charge the card's issuer refused: a class whose superclass is generic in RBS.
class Payments::Declined < KeyError
end
