# frozen_string_literal: true

require 'rspec'

describe 'config/blocked_hostnames.txt' do
  let(:template) { haproxy_job.template('config/blocked_hostnames.txt') }

  context 'when ha_proxy.blocked_hostnames is not provided' do
    it 'renders no hostnames' do
      result = template.render({ 'ha_proxy' => {} })
      expect(result).not_to include('evil.example.com')
      expect(result.lines.reject { |l| l.strip.empty? || l.strip.start_with?('#') }).to be_empty
    end
  end

  context 'when ha_proxy.blocked_hostnames is provided' do
    it 'renders each hostname on its own line' do
      result = template.render({
        'ha_proxy' => {
          'blocked_hostnames' => ['evil.example.com', 'malicious.example.org']
        }
      })
      expect(result).to include('evil.example.com')
      expect(result).to include('malicious.example.org')
    end

    it 'renders a single hostname' do
      result = template.render({
        'ha_proxy' => {
          'blocked_hostnames' => ['evil.example.com']
        }
      })
      expect(result).to include('evil.example.com')
    end
  end
end
