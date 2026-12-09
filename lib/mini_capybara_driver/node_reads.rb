# frozen_string_literal: true

module MiniCapybaraDriver
  class BrowserError < StandardError
  end

  class BrowserTimeout < BrowserError
  end

  module BatchedNodeReads
    class StaleElement < StandardError
    end

    def self.with_stale_check
      yield
    rescue BrowserError => error
      case error.message
      when /Element is not attached to the DOM/,
           /Execution context was destroyed, most likely because of a navigation/,
           /Cannot find context with specified id/,
           /Unable to adopt element handle from a different document/,
           /error in channel "content::page": exception while running method "adoptNode"/,
           /(: Shadow DOM element - no XPath :)/
        raise StaleElement, error.message
      else
        raise
      end
    end

    READ_ELEMENT = <<~JS
      (element, readText) => {
        if (!element.isConnected) {
          throw new Error('Element is not attached to the DOM');
        }
        const visible = (() => {
          let current = element;
          if (current.tagName === 'AREA') {
            const mapName = document.evaluate('./ancestor::map/@name', current, null, XPathResult.STRING_TYPE, null).stringValue;
            current = document.querySelector(`img[usemap='#${mapName}']`);
            if (!current) {
              return false;
            }
          }
          let forcedVisible = false;
          while (current) {
            const style = window.getComputedStyle(current);
            if (style.visibility === 'visible') {
              forcedVisible = true;
            }
            if (style.display === 'none' ||
                (style.visibility === 'hidden' && !forcedVisible) ||
                parseFloat(style.opacity) === 0) {
              return false;
            }
            let parent = current.parentElement;
            if (!parent) {
              const root = Node.prototype.getRootNode.call(current);
              parent = root instanceof ShadowRoot ? root.host : null;
            }
            if (parent && parent.tagName === 'DETAILS' && !parent.open && current.tagName !== 'SUMMARY') {
              return false;
            }
            current = parent;
          }
          return true;
        })();
        if (!readText) {
          return visible;
        }
        if (!visible) {
          return '';
        }
        return element.nodeName === 'TEXTAREA' || element instanceof SVGElement
          ? element.textContent : element.innerText;
      }
    JS

    SELECTORS = File.read(File.join(__dir__, "browser-selectors.js")).freeze
    SELECT = <<~JS.freeze
      function(...args) {
        return (#{SELECTORS}).apply(this === globalThis ? document : this, args);
      }
    JS
    SELECT_WITH_VISIBILITY = <<~JS.freeze
      function(...args) {
        const matches = (#{SELECT}).apply(this, args);
        const readElement = #{READ_ELEMENT};
        return matches.map(element => [element, readElement(element, false)]);
      }
    JS
    private_constant :SELECTORS

    def visible?
      read_element(read_text: false)
    end

    def visible_text
      read_element(read_text: true)
        .to_s
        .scrub
        .gsub(/\A[[:space:]&&[^\u00a0]]+/, "")
        .gsub(/[[:space:]&&[^\u00a0]]+\z/, "")
        .gsub(/\n+/, "\n")
        .tr("\u00a0", " ")
    end

    private

    def normalize_all_text(text)
      text
        .to_s
        .gsub(/[\u200b\u200e\u200f]/, "")
        .gsub(/[\ \n\f\t\v\u2028\u2029]+/, " ")
        .gsub(/\A[[:space:]&&[^\u00a0]]+/, "")
        .gsub(/[[:space:]&&[^\u00a0]]+\z/, "")
        .tr("\u00a0", " ")
    end

    def read_element(read_text:)
      BatchedNodeReads.with_stale_check { @element.evaluate(READ_ELEMENT, arg: read_text) }
    end
  end
end
