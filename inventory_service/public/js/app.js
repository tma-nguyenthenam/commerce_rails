document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('[data-component]').forEach(el => {
    const component = el.dataset.component;
    switch (component) {
      case 'user-menu-dropdown':
        new UserMenuDropdownComponent(el);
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
    if(this.isError || this.isCached) return;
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

class UserMenuDropdownComponent extends BaseComponent {
  init() {
    this.data = JSON.parse(this.container.dataset.menu) || {};
    this.dropdown = this.container;
    this.toggle = this.dropdown.querySelector(".dropdown-toggle");
    this.menu = this.dropdown.querySelector(".dropdown-menu");
    this.warehouseSubmenu = new WarehouseSubmenu();

    this.render((root) => {
      const warehouseSubmenu = new WarehouseSubmenu({
        root: root,
        url: this.data.warehousesApiUrl,
        onAddWarehouse() {
          console.log("Add warehouse clicked");
        }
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
    this.container.addEventListener("click", (event) => {
      if (!this.dropdown.contains(event.target)) {
        this.setOpen(false);
      }
    });

    this.toggle.addEventListener("click", () => {
      this.setOpen(this.toggle.getAttribute("aria-expanded") !== "true");
    });

    this.container.addEventListener("click", (event) => {
      if (!this.dropdown.contains(event.target)) {
        this.setOpen(false);
      }
    });

    this.container.addEventListener("keydown", (event) => {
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