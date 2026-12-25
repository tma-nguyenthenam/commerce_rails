/* =========================================================
   BASE CONTROLLER
========================================================= */

class BaseController {
  constructor(container) {
    if (container.dataset.ref && BaseController.refs[container.dataset.ref]) {
      return BaseController.refs[container.dataset.ref];
    }

    this.container = container;
    this.ref = Math.random().toString(36).slice(2, 11);

    BaseController.refs[this.ref] = this;
    container.dataset.ref = this.ref;

    this.init();
  }

  init() { }

  render() { }

  async pollRequest(url, signal) {
    const response = await fetch(url, {
      method: "GET",
      credentials: "same-origin",
      headers: {
        Accept: "application/json"
      },
      signal
    });

    if (!response.ok) {
      throw new Error(`Polling failed: ${response.status}`);
    }

    return response.json();
  }

  $(selector) {
    return this.container.querySelector(selector);
  }

  $$(selector) {
    return this.container.querySelectorAll(selector);
  }

  destroy() {
    delete BaseController.refs[this.ref];
    delete this.container.dataset.ref;
  }
}

BaseController.refs = {};


/* =========================================================
   SHARED MESSAGE HELPER
========================================================= */

const MessageHelper = {
  now() {
    const d = new Date();

    return (
      String(d.getHours()).padStart(2, "0") +
      ":" +
      String(d.getMinutes()).padStart(2, "0")
    );
  },

  add(container, who, text, time = this.now()) {
    const div = document.createElement("div");
    div.className = "msg " + who;

    // Use textContent to safely handle user input.
    div.textContent = text;

    const span = document.createElement("span");
    span.className = "time";
    span.textContent = time;

    div.appendChild(span);
    container.appendChild(div);

    container.scrollTop = container.scrollHeight;

    return div;
  }
};

/* =========================================================
   CHAT POPUP CONTROLLER
========================================================= */

class ChatPopupController extends BaseController {
  init() {
    this.fab = this.$("#chatFab");
    this.popup = this.$("#chatPopup");
    this.fabBadge = this.$("#fabBadge");
    this.popupMsgs = this.$("#popupMsgs");

    this.popupMin = this.$("#popupMin");
    this.popupForm = this.$("#popupForm");
    this.popupText = this.$("#popupText");

    this.renderedMessageIds = new Set();
    this.lastMessageId = 0;

    this.replyTimer = null;
    this.conversation = null;

    this.render();
    this.addEventListeners();

    this.loadConversation().catch(console.error);
  }

  render() {
    this.fabBadge.classList.add("show");
  }

  addEventListeners() {
    this.fab.addEventListener("click", () => this.open());

    this.popupMin.addEventListener("click", () => this.close());

    this.popupForm.addEventListener("submit", (e) => {
      this.submit(e);
    });

    this.$$(".quick-replies button").forEach((button) => {
      button.addEventListener("click", () => {
        this.quickReply(button.dataset.q);
      });
    });
  }

  open() {
    this.popup.classList.add("open");
    this.fab.style.display = "none";
    this.fabBadge.classList.remove("show");

    this.scrollToBottom();
  }

  close() {
    this.popup.classList.remove("open");
    this.fab.style.display = "block";
  }

  hide() {
    this.popup.classList.remove("open");
    this.fab.style.display = "none";
  }

  show() {
    if (!this.popup.classList.contains("open")) {
      this.fab.style.display = "block";
    }
  }

  scrollToBottom() {
    this.popupMsgs.scrollTop = this.popupMsgs.scrollHeight;
  }

  addMessage(who, text) {
    return MessageHelper.add(this.popupMsgs, who, text);
  }

  botReply(text) {
    this.replyTimer = setTimeout(() => {
      this.addMessage("them", text);

      if (!this.popup.classList.contains("open")) {
        this.fabBadge.classList.add("show");
      }

      this.replyTimer = null;
    }, 900);
  }

  async submit(e) {
    e.preventDefault();

    const text = this.popupText.value.trim();

    if (!text) return;

    if (!this.conversation) {
      alert("Please start a conversation first.");
      return;
    }

    const input = this.popupText;
    const button = this.popupForm.querySelector('[type="submit"]');

    input.disabled = true;
    if (button) button.disabled = true;

    try {
      await this.sendMessage(text);
      input.value = "";
    } catch (error) {
      console.error(error);
      alert(error.message);
    } finally {
      input.disabled = false;
      if (button) button.disabled = false;
    }
  }

  quickReply(text) {
    if (!text) return;

    this.addMessage("me", text);

    this.botReply(
      "Got it! I've noted that down for you. Anything else? 😊"
    );
  }

  appendMessage(message) {
    const id = Number(message.id);

    if (!Number.isSafeInteger(id) || id <= 0) return false;

    // Already rendered? Skip.
    if (this.renderedMessageIds.has(id)) {
      return false;
    }

    const who = message.sender_role === "customer"
      ? "me"
      : "them";

    const time = new Date(message.created_at)
      .toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit"
      });

    MessageHelper.add(
      this.popupMsgs,
      who,
      message.body || "",
      time
    );

    // Remember rendered message.
    this.renderedMessageIds.add(id);

    // Update polling cursor.
    this.lastMessageId = Math.max(
      this.lastMessageId,
      id
    );

    return true;
  }

  async request(path, options = {}) {
    const token = document.querySelector(
      'meta[name="csrf-token"]'
    )?.content;

    const response = await fetch(
      `/chat/api/v1/customer${path}`,
      {
        ...options,
        credentials: "same-origin",
        headers: {
          Accept: "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": token || "",
          ...options.headers
        }
      }
    );

    const data = await response.json();

    if (!response.ok) {
      const error = new Error(
        data.error?.message || "Request failed"
      );

      error.status = response.status;
      error.code = data.error?.code;

      throw error;
    }

    return data;
  }

  async loadConversation() {
    try {
      const data = await this.request("/conversation");

      this.conversation = data.conversation;

      await this.loadMessages();

      return this.conversation;
    } catch (error) {
      if (error.code === "conversation_not_found") {
        this.conversation = null;
        return null;
      }

      throw error;
    }
  }

  async createConversation(name, email) {
    const data = await this.request("/conversation", {
      method: "POST",
      body: JSON.stringify({
        conversation: {
          customer_name: name,
          customer_email: email
        }
      })
    });

    this.conversation = data.conversation;

    return this.conversation;
  }

  async loadMessages() {
    const data = await this.request("/conversation/messages");

    // this.lastMessageId = Math.max(
    //   0,
    //   ...data.messages.map(message => message.id)
    // );

    this.startPolling();

    this.popupMsgs.replaceChildren();

    this.renderedMessageIds.clear();
    this.lastMessageId = 0;

    // data.messages.forEach((message) => {
    //   const who = message.sender_role === "customer"
    //     ? "me"
    //     : "them";

    //   MessageHelper.add(
    //     this.popupMsgs,
    //     who,
    //     message.body || "",
    //     new Date(message.created_at)
    //       .toLocaleTimeString([], {
    //         hour: "2-digit",
    //         minute: "2-digit"
    //       })
    //   );
    // });

    data.messages.forEach((message) => {
      this.appendMessage(message);
    });
  }

  async sendMessage(text) {
    const data = await this.request("/conversation/messages", {
      method: "POST",
      body: JSON.stringify({
        message: {
          body: text,
          message_type: "text"
        }
      })
    });

    // this.addMessage("me", data.message.body);
    this.appendMessage(data.message);

    return data.message;
  }

  startPolling() {
    if (this.polling) return;

    this.polling = true;
    this.lastMessageId ||= 0;

    this.pollMessages();
  }

  async pollMessages() {
    while (this.polling) {
      this.pollAbortController = new AbortController();

      try {
        const url =
          "/chat/api/v1/customer/conversation/messages/poll" +
          `?after_id=${this.lastMessageId}`;

        const data = await this.pollRequest(
          url,
          this.pollAbortController.signal
        );

        if (!this.polling) break;

        // data.messages.forEach((message) => {
        //   const who = message.sender_role === "customer"
        //     ? "me"
        //     : "them";

        //   this.addMessage(who, message.body || "");
        // });

        let newMessages = 0;

        data.messages.forEach((message) => {
          if (this.appendMessage(message)) {
            newMessages++;
          }
        });

        this.lastMessageId = Math.max(
          this.lastMessageId,
          data.last_message_id || 0
        );

        let newIncoming = 0;

        data.messages.forEach((message) => {
          const appended = this.appendMessage(message);

          if (appended && message.sender_role === "seller") {
            newIncoming++;
          }
        });

        if (
          newIncoming > 0 &&
          !this.popup.classList.contains("open")
        ) {
          this.fabBadge.classList.add("show");
        }

        if (
          data.messages.length &&
          !this.popup.classList.contains("open")
        ) {
          this.fabBadge.classList.add("show");
        }

      } catch (error) {
        if (!this.polling) break;

        if (error.name !== "AbortError") {
          console.error("Customer polling error:", error);
        }

        await new Promise(resolve => setTimeout(resolve, 3000));
      }
    }
  }

  stopPolling() {
    this.polling = false;

    this.pollAbortController?.abort();
  }

  destroy() {
    if (this.replyTimer) {
      clearTimeout(this.replyTimer);
    }

    super.destroy();
  }
}

/* =========================================================
   SELLER INBOX CONTROLLER
========================================================= */

class SellerInboxController extends BaseController {
  init() {
    this.apiBase = "/chat/api/v1/seller";

    this.conversations = [];
    this.selected = null;
    this.messages = [];
    this.renderedMessageIds = new Set();
    this.lastMessageId = 0;

    // this.conversations = conversations;
    // this.selected = this.conversations[0];

    this.convListEl = this.$("#convList");
    this.convSearch = this.$("#convSearch");

    this.paneHead = this.$("#paneHead");
    this.paneMsgs = this.$("#paneMsgs");

    this.paneForm = this.$("#paneForm");
    this.paneText = this.$("#paneText");

    // this.render();
    this.addEventListeners();
    this.loadConversations();
  }

  render() {
    this.renderConvList();
    this.renderPane();
  }

  addEventListeners() {
    this.convSearch.addEventListener("input", (e) => {
      this.renderConvList(e.target.value);
    });

    this.paneForm.addEventListener("submit", (e) => {
      this.submit(e);
    });
  }

  appendMessage(message) {
    const id = Number(message.id);

    if (!Number.isSafeInteger(id) || id <= 0) return false;

    if (this.renderedMessageIds.has(id)) {
      return false;
    }

    const who = message.sender_role === "seller"
      ? "me"
      : "them";

    const time = new Date(message.created_at)
      .toLocaleTimeString([], {
        hour: "2-digit",
        minute: "2-digit"
      });

    MessageHelper.add(
      this.paneMsgs,
      who,
      message.body || "",
      time
    );

    this.renderedMessageIds.add(id);

    this.lastMessageId = Math.max(
      this.lastMessageId,
      id
    );

    return true;
  }

  renderConvList(filter = "") {
    this.convListEl.innerHTML = "";

    const items = this.conversations.filter((c) => {
      const keyword = filter.toLowerCase();

      return (
        c.customer_name.toLowerCase().includes(keyword)
        || c.last_message?.body.toLowerCase().includes(keyword)
      );
    });

    items.forEach((c) => {
      const item = document.createElement("div");

      item.className =
        "conv-item" +
        (c.unread ? " unread" : "") +
        (c.id === this.selected?.id ? " selected" : "");

        const time = new Date(c.last_message_at)
        .toLocaleTimeString([], {
          hour: "2-digit",
          minute: "2-digit"
        });

      // Data is static here, but escape interpolated text if
      // conversations later come from users or an API.
      item.innerHTML = `
        <div class="avatar" style="background:${c.color || 'var(--brand)'}">
          ${c.customer_name.charAt(0)}
          <span class="dot ${c.online ? "online" : ""}"></span>
        </div>

        <div class="c-info">
          <div class="c-name">
            <span>${c.customer_name}</span>
            <span class="t">${time}</span>
          </div>

          <div class="c-last">${c.last_message?.body}</div>
        </div>

        ${c.unread
          ? `<span class="badge">${c.unread}</span>`
          : ""
        }
      `;

      item.addEventListener("click", () => {
        this.selectConv(c);
      });

      this.convListEl.appendChild(item);
    });
  }

  renderPane() {
    const c = this.selected;

    this.paneHead.innerHTML = `
      <div class="avatar" style="background:${c.color || 'var(--brand)'}">
        ${c.customer_name.charAt(0)}
      </div>

      <div>
        <div class="p-name">${c.customer_name}</div>
        <div class="p-sub">
          ${c.online ? "Online" : "Last seen recently"}
        </div>
      </div>

      <div class="actions">
        <button title="View order">🧾</button>
        <button title="More">⋯</button>
      </div>
    `;

    this.paneMsgs.innerHTML = "";

    const ref = document.createElement("div");
    ref.className = "order-ref";
    ref.textContent = "Order #2451 · 3 items · $128.40";

    this.paneMsgs.appendChild(ref);

    // this.messages.forEach((message) => {
    //   const time = new Date(message.created_at)
    //   .toLocaleTimeString([], {
    //     hour: "2-digit",
    //     minute: "2-digit"
    //   });

    //   MessageHelper.add(
    //     this.paneMsgs,
    //     message.sender_role == 'customer' ? 'them' : 'me',
    //     message.body,
    //     time
    //   );
    // });

    this.paneMsgs.scrollTop = this.paneMsgs.scrollHeight;
  }

  async selectConv(conversation) {
    this.stopPolling();
    conversation.unread = 0;

    this.selected = conversation;

    this.renderedMessageIds.clear();
    this.lastMessageId = 0;

    this.renderConvList(this.convSearch.value);
    // this.renderPane();

    await this.loadMessages(conversation.id);
    this.startPolling(conversation.id);
  }

  submit(e) {
    e.preventDefault();

    const text = this.paneText.value.trim();

    if (!text) return;

    const time = MessageHelper.now();

    this.selected.messages.push({
      who: "me",
      text,
      time
    });

    this.selected.last = text;
    this.selected.time = time;

    // MessageHelper.add(
    //   this.paneMsgs,
    //   "me",
    //   text,
    //   time
    // );

    this.paneText.value = "";

    this.sendMessage(this.selected.id, text);

    this.renderConvList(this.convSearch.value);
  }

  async request(path, options = {}) {
    const response = await fetch(
      `${this.apiBase}${path}`,
      {
        credentials: "same-origin",
        headers: {
          Accept: "application/json",
          ...options.headers
        },
        ...options
      }
    );

    const data = await response.json();

    if (!response.ok) {
      throw new Error(
        data.error?.message || "Request failed"
      );
    }

    return data;
  }

  async loadConversations() {
    const data = await this.request("/conversations");
    this.conversations = data.conversations;

    this.renderConvList();

    // this.startConversationListPolling()
  }

  async loadMessages(conversationId) {
    const data = await this.request(
      `/conversations/${conversationId}/messages`
    );

    this.paneMsgs.replaceChildren();

    this.renderedMessageIds.clear();
    this.lastMessageId = 0;
    // this.lastMessageId = Math.max(
    //   0,
    //   ...data.messages.map(message => message.id)
    // );

    this.messages = data.messages;
    this.selected.messages = data.messages || [];
    this.renderPane();

    data.messages.forEach((message) => {
      this.appendMessage(message);
    });
  }

  async sendMessage(conversationId, body) {
    const token = document.querySelector(
      'meta[name="csrf-token"]'
    )?.content;

    const data = await this.request(
      `/conversations/${conversationId}/messages`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": token || ""
        },
        body: JSON.stringify({
          message: {
            body,
            message_type: "text"
          }
        })
      }
    );

    if (this.selected?.id === conversationId) {
      this.appendMessage(data.message);
    }

    return data.message;
  }

  startPolling(conversationId) {
    this.stopPolling();

    this.polling = true;
    this.pollConversationId = conversationId;

    this.pollMessages(conversationId);
  }

  async pollMessages(conversationId) {
    while (
      this.polling &&
      this.pollConversationId === conversationId
    ) {
      this.pollAbortController = new AbortController();

      try {
        const url =
          `/chat/api/v1/seller/conversations/${conversationId}` +
          `/messages/poll?after_id=${this.lastMessageId || 0}`;

        const data = await this.pollRequest(
          url,
          this.pollAbortController.signal
        );

        if (
          !this.polling ||
          this.pollConversationId !== conversationId
        ) {
          break;
        }

        data.messages.forEach((message) => {
          const who = message.sender_role === "seller"
            ? "me"
            : "them";

          MessageHelper.add(
            this.paneMsgs,
            who,
            message.body || ""
          );
        });

        this.lastMessageId = Math.max(
          this.lastMessageId || 0,
          data.last_message_id
        );

      } catch (error) {
        if (!this.polling) break;

        if (error.name !== "AbortError") {
          console.error("Seller polling error:", error);
        }

        await new Promise(resolve => setTimeout(resolve, 3000));
      }
    }
  }

  stopPolling() {
    this.polling = false;

    this.pollAbortController?.abort();
  }

  startConversationListPolling() {
    this.conversationListTimer = setInterval(() => {
      this.loadConversations();
    }, 10000);
  }

  stopConversationListPolling() {
    clearInterval(this.conversationListTimer);
  }

  destroy() {
    if (this.conversationListTimer) {
      stopConversationListPolling();
    }

    super.destroy();
  }
}


/* =========================================================
   CONTROLLER INITIALIZATION
========================================================= */

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll("[data-controller]").forEach((el) => {
    const controller = el.dataset.controller;

    switch (controller) {
      case "chat-popup":
        new ChatPopupController(el);
        break;

      case "seller-inbox":
        new SellerInboxController(el);
        break;
    }
  });
});