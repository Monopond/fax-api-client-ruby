require_relative 'monopondSOAPClient'

# Inspect the bundled contract offline. No credentials or API calls are needed.
wsdl = File.join(__dir__, 'fax-v2.1.wsdl')
client = MonopondSOAPClientV2.new(WSSEToken.new('demo', 'offline'), wsdl)
puts client.client.operations
