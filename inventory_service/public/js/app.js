document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('[data-component]').forEach(el => {
    const component = el.dataset.component;
    switch (component) {
      case 'user-menu-dropdown':
        new UserMenuDropdownComponent(el);
        break;

      case 'warehouse-map':
        new WarehouseMapComponent(el);
        break;
    }
  });
});

class BaseComponent {
  constructor(container) {
    if (typeof container.dataset.ref !== 'undefined') {
      return BaseComponent.refs[container.dataset.ref];
    }
    this.container = container;
    this.ref = Math.random().toString(36).substr(2, 9);
    BaseComponent.refs[this.ref] = this;
    container.dataset.ref = this.ref;
    this.init();
  }
  init() { }
  render() { }
  destroy() {
    delete BaseComponent.refs[this.ref];
    delete this.container.dataset.ref;
  }
}
BaseComponent.refs = {};

class WarehouseSubmenu {
  constructor({ root, url, onAddWarehouse } = {}) {
    this.root = typeof root === "string"
      ? document.querySelector(root)
      : root;

    this.url = url;
    this.onAddWarehouse = onAddWarehouse;
    this.warehouses = [];
    this.statusMessage = "No warehouses found.";
    this.isError = false;
    this.isCached = false;
  }

  init() {
    if (!this.root) {
      throw new Error("WarehouseSubmenu: root element was not found.");
    }

    if (!this.url) {
      throw new Error("WarehouseSubmenu: a request URL is required.");
    }

    // Keep the existing parent menu item/trigger.
    this.root.querySelector(":scope > .submenu")?.remove();
    this.root.insertAdjacentHTML("beforeend", this.render());

    this.trigger =
      this.root.querySelector(":scope > .submenu-trigger") ||
      this.root.querySelector(":scope > a");

    this.searchInput = this.root.querySelector(".warehouse-search");
    this.addButton = this.root.querySelector(".add-warehouse-btn");
    this.list = this.root.querySelector(".warehouse-list");
    this.status = this.root.querySelector(".warehouse-status");

    this.trigger?.setAttribute("aria-haspopup", "true");
    this.trigger?.setAttribute("aria-expanded", "false");

    this.addEventListeners();
  }

  render() {
    return `
      <div class="submenu">
        <div>
          <label class="visually-hidden" for="warehouse-search">
            Search warehouses
          </label>

          <input
            id="warehouse-search"
            class="warehouse-search"
            type="search"
            placeholder="Search warehouses"
            autocomplete="off"
          >
        </div>
        <div class="menu-hr"></div>

        <div class="warehouse-submenu-header">
          <span class="warehouse-submenu-subtitle">Warehouses</span>
          <button
            class="add-warehouse-btn"
            type="button"
            aria-label="Add warehouse"
            title="Add warehouse"
          >
            <i class="fas fa-plus" aria-hidden="true"></i>
          </button>
        </div>

        <div class="warehouse-status" role="status" aria-live="polite">
          Loading warehouses…
        </div>

        <ul class="warehouse-list"></ul>
      </div>
    `;
  }

  addEventListeners() {
    this.addOpenCloseListeners();

    this.searchInput.addEventListener("input", () => {
      this.renderWarehouses();
    });

    this.addButton.addEventListener("click", () => {
      this.onAddWarehouse?.({ warehouses: this.warehouses });
    });
  }

  async loadWarehouses() {
    if (this.isError || this.isCached) return;
    this.statusMessage = "Loading warehouses…";
    this.renderWarehouses();

    try {
      const response = await fetch(this.url, {
        headers: { Accept: "application/json" }
      });

      if (!response.ok) {
        throw new Error(`Request failed (${response.status})`);
      }

      const data = await response.json();

      // Accept either a plain array or { warehouses: [...] }
      const warehouses = Array.isArray(data) ? data : data.warehouses;

      if (!Array.isArray(warehouses)) {
        throw new Error("The server response did not contain a warehouse list.");
      }

      this.warehouses = warehouses.filter(
        warehouse =>
          warehouse &&
          warehouse.id !== undefined &&
          warehouse.name !== undefined
      );

      this.isCached = true;
      this.isError = false;
      this.statusMessage = "No warehouses found.";
      this.renderWarehouses();
    } catch (error) {
      console.error("Could not load warehouses:", error);
      this.warehouses = [];
      this.statusMessage = "Could not load warehouses.";
      this.renderWarehouses();
      this.isError = true;
      this.isCached = false;
    }
  }

  renderWarehouses() {
    if (!this.list || !this.status) return;

    const query = this.searchInput.value.trim().toLocaleLowerCase();

    const filteredWarehouses = this.warehouses.filter(warehouse =>
      String(warehouse.name).toLocaleLowerCase().includes(query)
    );

    this.list.replaceChildren();

    for (const warehouse of filteredWarehouses) {
      const li = document.createElement("li");
      const link = document.createElement("a");

      link.href = `#w-${encodeURIComponent(String(warehouse.id))}`;
      link.textContent = String(warehouse.name);
      link.dataset.warehouseId = String(warehouse.id);

      li.append(link);
      this.list.append(li);
    }

    if (filteredWarehouses.length > 0) {
      this.status.hidden = true;
    } else {
      this.status.hidden = false;

      if (this.warehouses.length > 0 && query) {
        this.status.textContent = "No matching warehouses.";
      } else {
        this.status.textContent = this.statusMessage;
      }
    }
  }

  async setOpen(isOpen) {
    await this.loadWarehouses()
    this.root.classList.toggle("is-open", isOpen);
    this.trigger?.setAttribute("aria-expanded", String(isOpen));
  }

  async refresh() {
    this.isCached = false;
    await this.loadWarehouses();
  }

  addOpenCloseListeners() {
    // Open on hover.
    this.root.addEventListener("pointerenter", () => {
      this.setOpen(true);
    });

    // Close on pointer exit, unless keyboard focus is still inside.
    this.root.addEventListener("pointerleave", () => {
      if (!this.root.contains(document.activeElement)) {
        this.setOpen(false);
      }
    });

    // Support keyboard navigation.
    this.root.addEventListener("focusin", () => {
      this.setOpen(true);
    });

    this.root.addEventListener("focusout", () => {
      queueMicrotask(() => {
        if (!this.root.contains(document.activeElement)) {
          this.setOpen(false);
        }
      });
    });

    // Click the parent item to toggle the submenu, useful on touch screens.
    this.trigger?.addEventListener("click", event => {
      event.preventDefault();
      this.setOpen(!this.root.classList.contains("is-open"));
    });

    // Close on outside click.
    document.addEventListener("click", event => {
      if (!this.root.contains(event.target)) {
        this.setOpen(false);
      }
    });

    // Close with Escape and return focus to the trigger.
    this.root.addEventListener("keydown", event => {
      if (event.key === "Escape") {
        this.setOpen(false);
        this.trigger?.focus();
      }
    });
  }
}


class WarehouseModal {
  constructor({ url, onCreated = () => { } }) {
    this.url = url;
    this.onCreated = onCreated;
    this.modal = document.querySelector(".modal");
    this.render();
    this.dialog = document.querySelector("#warehouse-modal");
    this.form = document.querySelector("#warehouse-form");
    this.error = document.querySelector("#warehouse-error");
    this.submitButton = this.form.querySelector('[type="submit"]');

    this.form.addEventListener("submit", (event) => this.submit(event));
    this.dialog.querySelector(".warehouse-modal__close")
      .addEventListener("click", () => this.close());
    this.dialog.querySelector(".warehouse-modal__cancel")
      .addEventListener("click", () => this.close());

    // Clicking the backdrop closes the dialog.
    this.dialog.addEventListener("click", (event) => {
      if (event.target === this.dialog) this.close();
    });
  }

  render() {
    this.modal.innerHTML = this.markup();
  }

  markup() {
    return `
      <dialog id="warehouse-modal" class="warehouse-modal" aria-labelledby="warehouse-modal-title">
        <form id="warehouse-form">
          <header class="warehouse-modal__header">
            <h2 id="warehouse-modal-title">Add warehouse</h2>
            <button type="button" class="warehouse-modal__close" aria-label="Close"><svg xmlns="http://www.w3.org/2000/svg" width="1em" height="1em" viewBox="0 0 24 24"><title>close</title><path fill="currentColor" d="M6.4 19L5 17.6l5.6-5.6L5 6.4L6.4 5l5.6 5.6L17.6 5L19 6.4L13.4 12l5.6 5.6l-1.4 1.4l-5.6-5.6z"/></svg></button>
          </header>

          <label for="warehouse-code">Code</label>
          <input id="warehouse-code" name="code" required maxlength="50">

          <label for="warehouse-name">Name</label>
          <input id="warehouse-name" name="name" required maxlength="150">

          <p id="warehouse-error" class="warehouse-modal__error" role="alert" hidden></p>

          <footer class="warehouse-modal__footer">
            <button type="button" class="btn warehouse-modal__cancel">Cancel</button>
            <button type="submit" class="btn btn-primary warehouse-modal__submit">Add warehouse</button>
          </footer>
        </form>
      </dialog>
    `;
  }

  open() {
    this.error.hidden = true;
    this.error.textContent = "";
    this.dialog.showModal();
    this.form.querySelector('[name="code"]').focus();
  }

  close() {
    this.dialog.close();
  }

  async submit(event) {
    event.preventDefault();
    this.error.hidden = true;
    this.submitButton.disabled = true;

    const formData = new FormData(this.form);
    const warehouse = Object.fromEntries(formData.entries());

    try {
      const response = await fetch(this.url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Accept": "application/json"
        },
        credentials: "same-origin",
        body: JSON.stringify({ warehouse })
      });

      const result = await response.json();

      if (!response.ok) {
        throw new Error((result.errors || ["Could not add warehouse"]).join(", "));
      }

      this.form.reset();
      this.close();
      this.onCreated(result.warehouse);

      // Other UI components can listen for this to refresh their warehouse list.
      window.dispatchEvent(
        new CustomEvent("warehouse:created", { detail: result.warehouse })
      );
    } catch (error) {
      this.error.textContent = error.message || "Could not add warehouse.";
      this.error.hidden = false;
    } finally {
      this.submitButton.disabled = false;
    }
  }
}

class UserMenuDropdownComponent extends BaseComponent {
  init() {
    this.data = JSON.parse(this.container.dataset.menu) || {};
    this.dropdown = this.container;
    this.toggle = this.dropdown.querySelector(".dropdown-toggle");
    this.menu = this.dropdown.querySelector(".dropdown-menu");
    this.warehouseSubmenu = new WarehouseSubmenu();

    this.warehouseModal = new WarehouseModal({
      url: this.data.warehousesApiUrl,
      onCreated: (warehouse) => {
        this.warehouseSubmenu.refresh()
      }
    });

    this.render((root) => {
      const warehouseSubmenu = new WarehouseSubmenu({
        root: root,
        url: this.data.warehousesApiUrl,
        onAddWarehouse: () => this.warehouseModal.open()
      });
      warehouseSubmenu.init();
    });
    this.addEventListeners();
  }

  render(callback) {
    this.menu.innerHTML = this.markup();
    callback(this.menu.querySelector('.warehouse-submenu'));
  }

  markup() {
    return `
      <li class="has-submenu warehouse-submenu">
        <a class="menu-item" href="#warehouse">
          <i class="fas fa-warehouse"></i><span>Warehouse</span><span class="menu-warehouse-name">${this.data.warehouse}</span><i class="fas fa-chevron-right arrow"></i>
        </a>
      </li>
      <li><a class="menu-item" href="#settings"><i class="fas fa-cog icon"></i><span>Settings</span></a></li>
      <li>
        <form action="${this.data.logoutHref}" method="post">
          <button type="submit" class="menu-item"><i class="fas fa-sign-out-alt"></i><span>Sign out</span></button>
        </form>
      </li>
    `;
  }

  addEventListeners() {
    document.addEventListener("click", (event) => {
      if (!this.dropdown.contains(event.target)) {
        this.setOpen(false);
      }
    });

    this.toggle.addEventListener("click", () => {
      this.setOpen(this.toggle.getAttribute("aria-expanded") !== "true");
    });

    document.addEventListener("keydown", (event) => {
      if (event.key === "Escape" && this.menu.classList.contains("open")) {
        this.setOpen(false);
        this.toggle.focus();
      }
    })
  }

  setOpen(isOpen) {
    this.menu.classList.toggle("open", isOpen);
    this.toggle.setAttribute("aria-expanded", String(isOpen));
  }
}

class WarehouseMapComponent extends BaseComponent {
  init() {
    this.toggle = this.container.querySelector('.fullscreen-btn');
    this.addEventListeners();
  }

  addEventListeners() {
    this.toggle.addEventListener("click", () => {
      this.toggleFullscreen();
    });

    document.addEventListener('fullscreenchange', () => {
      const icon = document.querySelector('.fullscreen-btn i');
      if (document.fullscreenElement) {
        icon.className = 'fas fa-compress';
      } else {
        icon.className = 'fas fa-expand';
      }
    });
  }

  toggleFullscreen() {
    const container = document.getElementById('mapContainer');
    const icon = document.querySelector('.fullscreen-btn i');

    if (!document.fullscreenElement) {
      container.requestFullscreen().catch(err => {
        console.error(`Error attempting to enable fullscreen: ${err.message}`);
      });
    } else {
      document.exitFullscreen();
    }
  }
}
