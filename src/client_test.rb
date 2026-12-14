require 'minitest/autorun'
require_relative 'main'

class ClientTest < Minitest::Test
  def setup
    @token = WSSEToken.new('demo', 'a&b')
    @client = MonopondSOAPClientV2.new(@token, File.join(__dir__, 'fax-v2.1.wsdl'))
  end

  def assert_valid_payload(root)
    wsdl = Nokogiri::XML(File.read(File.join(__dir__, 'fax-v2.1.wsdl'))) { |cfg| cfg.strict.nonet }
    schema = Nokogiri::XML::Schema(wsdl.at_xpath('//*[local-name()="schema"]').to_xml)
    document = Nokogiri::XML::Document.new
    document.root = root.dup
    assert_empty schema.validate(document)
  end

  def test_contract
    assert_equal 'https://faxapi.monopond.com/api/fax/v2.1?wsdl', MPENV::PRODUCTION
    refute_equal MPENV::TEST, MPENV::PRODUCTION
    request = @client.client.build_request(:fax_status, message: { 'MessageRef' => 'demo' })
    assert_equal MPENV::PRODUCTION.delete_suffix('?wsdl'), request.url.to_s
    xml = Nokogiri::XML(request.body) { |config| config.strict.nonet }
    root = xml.at_xpath('//*[local-name()="FaxStatusRequest"]')
    assert_valid_payload(root)
    assert_equal 'https://api.monopond.com/fax/soap/v2.1', root.namespace.href
    assert_equal 'a&b', xml.at_xpath('//*[local-name()="Password"]').text
    assert_equal 'demo', root.at_xpath('MessageRef').text
  end

  def test_send_serialization_without_delivery
    message = MonopondFaxMessage.new('ref&1', '000')
    message.sendFrom = 'demo'
    message.documents = [MonopondDocument.new('test.txt', 'eA==')]
    message.blocklists = { dncr: true }
    message.scheduledStartTime = '2030-01-01T00:00:00Z'
    request = MonopondSendFaxRequest.new([message], nil)
    request.broadcastRef = 'b'
    body = MonopondSOAPClientV2::SendFaxRequestEnvelope.new.to_s(request, @token)
    xml = Nokogiri::XML(body) { |config| config.strict.nonet }
    root = xml.at_xpath('//*[local-name()="SendFaxRequest"]')
    assert_valid_payload(root)
    assert_equal 'https://api.monopond.com/fax/soap/v2.1', root.namespace.href
    assert_equal %w[BroadcastRef FaxMessages], root.element_children.map(&:name)
    fax = root.at_xpath('FaxMessages/FaxMessage')
    assert_equal %w[MessageRef SendTo SendFrom Documents Blocklists ScheduledStartTime], fax.element_children.map(&:name)
    assert_equal 'ref&1', fax.at_xpath('MessageRef').text
    assert_equal 'true', fax.at_xpath('Blocklists')['dncr']
  end

  def test_offline_example_builds_a_complete_send_request
    request = OfflineExample.prepare(@client)
    xml = Nokogiri::XML(request.body) { |config| config.strict.nonet }
    root = xml.at_xpath('//*[local-name()="SendFaxRequest"]')
    assert_valid_payload(root)
    assert_equal 'example-reference', root.at_xpath('FaxMessages/FaxMessage/MessageRef').text
    assert_equal 'EXAMPLE-ONLY', root.at_xpath('FaxMessages/FaxMessage/SendTo').text
    document = root.at_xpath('Documents/Document')
    assert_equal 'sample.txt', document.at_xpath('FileName').text
    assert_equal Base64.strict_encode64('Sample document'), document.at_xpath('FileData').text
    assert_equal '0', document.at_xpath('Order').text
  end

  def test_empty_response_elements
    # Savon can parse an empty SOAP response element as nil.
    assert_empty MonopondSendFaxResponse.new(nil).faxMessages
    status = MonopondFaxStatusResponse.new(nil)
    assert_empty status.faxMessages
    assert_nil status.faxStatusTotals
    assert_nil status.faxResultsTotals
  end

  def test_reference_required_and_control_messages_ordered
    stub = Object.new
    stub.define_singleton_method(:call) { |op, **options| [op, options] }
    @client.client = stub
    assert_raises(ArgumentError) { @client.stopFax(MonopondStopFaxRequest.new) }
    req = MonopondPauseFaxRequest.new
    req.broadcastRef, req.messageRef = 'group', 'one'
    op, opts = @client.pauseFax(req)
    assert_equal :pause_fax, op
    assert_equal %w[MessageRef BroadcastRef], opts[:message].keys
    assert_equal '', opts[:soap_action]
  end

  def test_optional_totals_and_nested_single_and_multiple_results
    row = { :@message_ref => 'one', fax_details: { :@send_from => 'demo' },
            fax_results: { fax_result: [{ :@result => 'failed', error: { :@code => '99' } },
                                       { :@result => 'success' }] } }
    response = MonopondFaxStatusResponse.new(fax_messages: { fax_message: row })
    assert_nil response.faxStatusTotals
    fax = response.faxMessages.fetch(0)
    assert_equal 'demo', fax.faxDetails.sendFrom
    assert_equal '99', fax.faxResults.first.error.code
    assert_nil fax.faxResults.last.error
    assert_equal 2, MonopondSendFaxResponse.new(fax_messages: { fax_message: [row, row] }).faxMessages.size
    assert_empty MonopondSendFaxResponse.new({}).faxMessages
  end
end
