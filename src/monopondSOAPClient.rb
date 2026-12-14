require 'builder'
require 'savon'

class MonopondSOAPClientV2
  NAMESPACE = 'https://api.monopond.com/fax/soap/v2.1'.freeze
  attr_accessor :wsdl, :wssetoken, :client

  def initialize(wssetoken, wsdl, namespace: NAMESPACE)
    @wssetoken = wssetoken
    @wsdl = wsdl
    @namespace = namespace
    @client = Savon.client(wsdl: wsdl, log: false, ssl_verify_mode: :peer,
                           wsse_auth: [wssetoken.username, wssetoken.password],
                           env_namespace: :soapenv, namespace: namespace,
                           namespace_identifier: :v2)
  end

  class SendFaxRequestEnvelope
    def to_s(request, token, namespace = NAMESPACE)
      xml = Builder::XmlMarkup.new
      xml.tag!('soapenv:Envelope',
               'xmlns:soapenv' => 'http://schemas.xmlsoap.org/soap/envelope/',
               'xmlns:wsse' => 'http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd',
               'xmlns:v2' => namespace) do
        xml.tag!('soapenv:Header') do
          xml.tag!('wsse:Security', 'soapenv:mustUnderstand' => '1') do
            xml.tag!('wsse:UsernameToken') do
              xml.tag!('wsse:Username', token.username)
              xml.tag!('wsse:Password', token.password)
            end
          end
        end
        xml.tag!('soapenv:Body') do
          xml.tag!('v2:SendFaxRequest') do
            xml.BroadcastRef(request.broadcastRef) unless request.broadcastRef.nil?
            xml.SendRef(request.sendRef) unless request.sendRef.nil?
            xml.FaxMessages do
              request.faxMessages.each do |message|
                xml.FaxMessage do
                  xml.MessageRef(message.messageRef)
                  xml.SendTo(message.sendTo)
                  xml.SendFrom(message.sendFrom) unless message.sendFrom.nil?
                  options(xml, message)
                end
              end
            end
            options(xml, request, global: true)
          end
        end
      end
      xml.target!
    end

    private

    # The schema places SendFrom differently on the request and on each message.
    def options(xml, item, global: false)
      unless item.documents.nil?
        xml.Documents do
          item.documents.each do |document|
            xml.Document do
              xml.FileName(document.fileName)
              xml.FileData(document.fileData)
              xml.Order(document.order || 0)
            end
          end
        end
      end
      xml.Resolution(item.resolution) unless item.resolution.nil?
      xml.Blocklists(item.blocklists) unless item.blocklists.nil?
      xml.SendFrom(item.sendFrom) if global && !item.sendFrom.nil?
      xml.ScheduledStartTime(item.scheduledStartTime) unless item.scheduledStartTime.nil?
      xml.Retries(item.retries) unless item.retries.nil?
      xml.BusyRetries(item.busyRetries) unless item.busyRetries.nil?
      xml.HeaderFormat(item.headerFormat) unless item.headerFormat.nil?
    end
  end

  # Use a local WSDL for offline previews. The returned request contains credentials.
  def build_send_fax_request(request)
    @client.build_request(:send_fax, **send_fax_options(request))
  end

  def sendFax(request)
    response = @client.call(:send_fax, **send_fax_options(request))
    MonopondSendFaxResponse.new(response.body.fetch(:send_fax_response))
  end

  def faxStatus(request)
    message = references(request)
    message['Verbosity'] = request.verbosity unless request.verbosity.nil?
    response = @client.call(:fax_status, message: message, soap_action: '')
    MonopondFaxStatusResponse.new(response.body.fetch(:fax_status_response))
  end

  def stopFax(request)
    @client.call(:stop_fax, message: references(request), soap_action: '')
  end

  def pauseFax(request)
    @client.call(:pause_fax, message: references(request), soap_action: '')
  end

  def resumeFax(request)
    @client.call(:resume_fax, message: references(request), soap_action: '')
  end

  private

  def send_fax_options(request)
    body = SendFaxRequestEnvelope.new.to_s(request, @wssetoken, @namespace)
    { xml: body, soap_action: '' }
  end

  def references(request)
    refs = { 'MessageRef' => request.messageRef, 'SendRef' => request.sendRef,
             'BroadcastRef' => request.broadcastRef }.compact
    raise ArgumentError, 'Supply a nonblank fax reference' if refs.empty? || refs.values.any? { |v| v.to_s.strip.empty? }

    refs
  end
end

class MPENV
  PRODUCTION = 'https://faxapi.monopond.com/api/fax/v2.1?wsdl'
  TEST = 'https://test.api.monopond.com/fax/soap/v2/?wsdl'
  LOCAL = 'http://localhost:8000/fax/soap/v2?wsdl'
end

class WSSEToken
  attr_accessor :username, :password
  def initialize (username, password)
    @username = username
    @password = password
  end
end

class MonopondDocument
  attr_accessor :fileName, :fileData, :order
  def initialize (fileName, fileData)
    @fileName = fileName
    @fileData = fileData
  end
end

class MonopondFaxMessage
  attr_accessor :messageRef, :sendTo, :sendFrom, :documents, :resolution,
                :scheduledStartTime, :blocklists, :retries, :busyRetries, :headerFormat
  def initialize (messageRef, sendTo)
    @messageRef = messageRef
    @sendTo = sendTo
  end
end

class MonopondFaxDetailsResponse
  attr_accessor :sendFrom, :resolution, :retries, :busyRetries, :headerFormat
  def initialize (response)
    @sendFrom = response[:@send_from]
    @resolution = response[:@resolution]
    @retries = response[:@retries]
    @busyRetries = response[:@busy_retries]
    @headerFormat = response[:@header_format]
  end
end

class MonopondFaxResultsResponse
  attr_accessor :attempt, :result, :error, :cost, :pages,
                :scheduledStartTime, :dateCallStarted, :dateCallEnded
  def initialize (response)
    @attempt = response[:@attempt]
    @result = response[:@result]
    error = response[:error] || response[:@error]
    @error = MonopondFaxErrorResponse.new(error) if error
    @cost = response[:@cost]
    @pages = response[:@pages]
    @scheduledStartTime = response[:@scheduled_start_time]
    @dateCallStarted = response[:@date_call_started]
    @dateCallEnded = response[:@date_call_ended]
  end
end

class MonopondFaxErrorResponse
  attr_accessor :code, :name
  def initialize (response)
    @code = response[:@code]
    @name = response[:@name]
  end
end

class MonopondFaxMessageResponse
  attr_accessor :status, :sendTo, :broadcastRef, :sendRef,
                :messageRef, :faxDetails, :faxResults
  def initialize (response)
    @status = response[:@status]
    @sendTo = response[:@send_to]
    @broadcastRef = response[:@broadcast_ref]
    @sendRef = response[:@send_ref]
    @messageRef = response[:@message_ref]

    details = response[:fax_details] || response[:@fax_details]
    @faxDetails = MonopondFaxDetailsResponse.new(details) if details
    results = response.dig(:fax_results, :fax_result) || response[:@fax_results]
    if results
      rows = results.is_a?(Array) ? results : [results]
      @faxResults = rows.map { |row| MonopondFaxResultsResponse.new(row) }
    end
  end
end

class MonopondFaxStatusTotalsResponse
  attr_accessor :pending, :processing, :queued, :starting, :sending,
                :pausing, :paused, :resuming, :stopping, :finalizing, :done
  def initialize (response)
    unless response[:@pending].nil?
      @pending = response[:@pending]
    end

    unless response[:@processing].nil?
      @processing = response[:@processing]
    end

    unless response[:@queued].nil?
      @queued = response[:@queued]
    end

    unless response[:@starting].nil?
      @starting = response[:@starting]
    end

    unless response[:@sending].nil?
      @sending = response[:@sending]
    end

    unless response[:@pausing].nil?
      @pausing = response[:@pausing]
    end

    unless response[:@paused].nil?
      @paused = response[:@paused]
    end

    unless response[:@resuming].nil?
      @resuming = response[:@resuming]
    end

    unless response[:@stopping].nil?
      @stopping = response[:@stopping]
    end

    unless response[:@finalizing].nil?
      @finalizing = response[:@finalizing]
    end

    unless response[:@done].nil?
      @done = response[:@done]
    end
  end
end

class MonopondFaxResultTotalsResponse
  attr_accessor :success, :blocked, :failed, :totalAttempts,
                :totalFaxDuration, :totalPages
  def initialize (response)
    unless response[:@success].nil?
      @success = response[:@success]
    end

    unless response[:@blocked].nil?
      @blocked = response[:@blocked]
    end

    unless response[:@failed].nil?
      @failed = response[:@failed]
    end

    unless response[:@total_attempts].nil?
      @totalAttempts = response[:@total_attempts]
    end

    unless response[:@total_fax_duration].nil?
      @totalFaxDuration = response[:@total_fax_duration]
    end

    unless response[:@total_pages].nil?
      @totalPages = response[:@total_pages]
    end
  end
end

class MonopondSendFaxRequest
  attr_accessor :broadcastRef, :sendRef, :faxMessages, :sendFrom, :documents,
                :resolution, :scheduledStartTime, :blocklists, :retries,
                :busyRetries, :headerFormat
  def initialize (faxMessages, documents)
    @faxMessages = faxMessages
    @documents = documents
  end
end

class MonopondSendFaxResponse
  attr_accessor :faxMessages

  def initialize(response)
    rows = response&.dig(:fax_messages, :fax_message)
    rows = [rows] unless rows.is_a?(Array)
    @faxMessages = rows.compact.map { |row| MonopondFaxMessageResponse.new(row) }
  end
end

class MonopondFaxStatusRequest
  attr_accessor :broadcastRef, :messageRef, :sendRef, :verbosity
end

class MonopondFaxStatusResponse < MonopondSendFaxResponse
  attr_accessor :faxStatusTotals, :faxResultsTotals

  def initialize(response)
    super
    return if response.nil?

    @faxStatusTotals = MonopondFaxStatusTotalsResponse.new(response[:fax_status_totals]) if response[:fax_status_totals]
    @faxResultsTotals = MonopondFaxResultTotalsResponse.new(response[:fax_results_totals]) if response[:fax_results_totals]
  end
end

class MonopondStopFaxRequest
  attr_accessor :broadcastRef, :messageRef, :sendRef
end

class MonopondPauseFaxRequest < MonopondStopFaxRequest; end
class MonopondResumeFaxRequest < MonopondStopFaxRequest; end
class MonopondStopFaxResponse < MonopondSendFaxResponse; end
class MonopondPauseFaxResponse < MonopondSendFaxResponse; end
class MonopondResumeFaxResponse < MonopondSendFaxResponse; end
