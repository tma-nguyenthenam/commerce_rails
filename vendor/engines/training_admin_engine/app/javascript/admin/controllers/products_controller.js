import BaseComponent from "components/base_component";

export class ProductsController extends BaseComponent {
  init() {
    this.container = document.getElementById("container");
    this.loadProducts();
  }

  async loadProducts() {
    try {
      const loader = document.createElement("div");
      loader.classList.add("loader");
      loader.classList.add("loader_bubble");
      this.container.appendChild(loader);
      const apiUrl = document.getElementById("api_v1_dashboard_api_products_path")?.value;
      const response = await fetch(apiUrl);

      if (!response.ok) {
        throw new Error(`Request failed: ${response.status}`);
      }

      const result = await response.json();

      this.products = Array.isArray(result)
        ? result
        : result.products ?? result.data ?? result.results ?? [];

      this.render();
    } catch (error) {
      this.container.textContent = `Could not load products: ${error.message}`;
    }
  }

  formatPrice(price) {
    return new Intl.NumberFormat("vi-VN", {
      style: "currency",
      currency: "VND",
      maximumFractionDigits: 0,
    }).format(Number(price));
  }

  formatDateTime(value) {
    const date = new Date(value);

    if (Number.isNaN(date.getTime())) {
      return "—";
    }

    const pad = (number) => String(number).padStart(2, "0");

    return `${pad(date.getUTCDate())}-${pad(
      date.getUTCMonth() + 1
    )}-${date.getUTCFullYear()} ${pad(date.getUTCHours())}:${pad(
      date.getUTCMinutes()
    )}`;
  }

  formatDetailValue(key, value) {
    if (value == null || value === "") {
      return "—";
    }

    if (key === "price") {
      return this.formatPrice(value);
    }

    if (key === "created_at" || key === "updated_at") {
      return this.formatDateTime(value);
    }

    if (typeof value === "object") {
      return JSON.stringify(value, null, 2);
    }

    return String(value);
  }

  openModal(title, content) {
    const overlay = document.createElement("div");
    overlay.setAttribute("role", "presentation");
    overlay.style.cssText = `
      position: fixed;
      inset: 0;
      z-index: 1000;
      display: flex;
      align-items: center;
      justify-content: center;
      padding: 16px;
      background: rgba(0, 0, 0, 0.5);
    `;

    const modal = document.createElement("section");
    modal.setAttribute("role", "dialog");
    modal.setAttribute("aria-modal", "true");
    modal.setAttribute("aria-label", title);
    modal.style.cssText = `
      box-sizing: border-box;
      width: min(600px, 100%);
      max-height: 85vh;
      overflow: auto;
      padding: 20px;
      border-radius: 8px;
      background: white;
      color: #222;
    `;

    const heading = document.createElement("h2");
    heading.textContent = title;

    const closeButton = document.createElement("button");
    closeButton.type = "button";
    closeButton.textContent = "Close";
    closeButton.style.marginBottom = "16px";

    const close = () => {
      overlay.remove();
      document.removeEventListener("keydown", onKeyDown);
    };

    const onKeyDown = (event) => {
      if (event.key === "Escape") close();
    };

    closeButton.addEventListener("click", close);
    overlay.addEventListener("click", (event) => {
      if (event.target === overlay) close();
    });
    document.addEventListener("keydown", onKeyDown);

    modal.append(heading, closeButton, content);
    overlay.appendChild(modal);
    document.body.appendChild(overlay);
    closeButton.focus();

    return close;
  }

  showDetails(product) {
    const details = document.createElement("dl");
    details.style.cssText = `
      display: grid;
      grid-template-columns: minmax(110px, auto) 1fr;
      gap: 10px 16px;
      margin: 0;
    `;

    Object.entries(product).forEach(([key, value]) => {
      const term = document.createElement("dt");
      term.textContent = key;
      term.style.fontWeight = "bold";

      const description = document.createElement("dd");
      description.textContent = this.formatDetailValue(key, value);
      description.style.cssText = "margin: 0; overflow-wrap: anywhere;";

      details.append(term, description);
    });

    this.openModal(`Product details: ${product.name}`, details);
  }

  editProduct(product) {
    const form = document.createElement("form");

    const fields = [
      { label: "Name", name: "name", value: product.name, type: "text" },
      { label: "Price (VND)", name: "price", value: product.price, type: "number" },
      { label: "Stock", name: "stock", value: product.stock, type: "number" },
    ];

    fields.forEach(({ label, name, value, type }) => {
      const wrapper = document.createElement("div");
      wrapper.style.marginBottom = "12px";

      const fieldLabel = document.createElement("label");
      fieldLabel.textContent = label;
      fieldLabel.htmlFor = `product-${name}`;

      const input = document.createElement("input");
      input.id = `product-${name}`;
      input.name = name;
      input.type = type;
      input.value = value;
      input.required = true;
      input.style.cssText = "display: block; box-sizing: border-box; width: 100%; padding: 8px;";

      wrapper.append(fieldLabel, input);
      form.appendChild(wrapper);
    });

    const saveButton = document.createElement("button");
    saveButton.type = "submit";
    saveButton.textContent = "Save changes";
    form.appendChild(saveButton);

    const close = this.openModal(`Edit product: ${product.name}`, form);

    form.addEventListener("submit", (event) => {
      event.preventDefault();

      const formData = new FormData(form);
      const name = String(formData.get("name")).trim();
      const price = Number(formData.get("price"));
      const stock = Number(formData.get("stock"));

      if (!name || !Number.isFinite(price) || !Number.isFinite(stock)) {
        return;
      }

      this.products = this.products.map((item) =>
        item.id === product.id
          ? { ...item, name, price: String(price), stock }
          : item
      );

      close();
      this.render();
    });
  }

  deleteProduct(product) {
    if (!window.confirm(`Delete "${product.name}"?`)) {
      return;
    }

    this.products = this.products.filter((item) => item.id !== product.id);
    this.render();
  }

  render() {
    const table = document.createElement("table");

    const columns = ["ID", "Name", "Price", "Stock", "Created at", "Updated at"];
    const thead = document.createElement("thead");
    const headerRow = document.createElement("tr");

    [...columns, "Actions"].forEach((heading) => {
      const th = document.createElement("th");
      th.textContent = heading;
      headerRow.appendChild(th);
    });

    thead.appendChild(headerRow);
    table.appendChild(thead);

    const tbody = document.createElement("tbody");

    this.products.forEach((product) => {
      const row = document.createElement("tr");

      const values = [
        product.id,
        null, // Product name is rendered as a clickable button.
        this.formatPrice(product.price),
        product.stock,
        this.formatDateTime(product.created_at),
        this.formatDateTime(product.updated_at),
      ];

      values.forEach((value, index) => {
        const cell = document.createElement("td");

        if (index === 1) {
          const nameButton = document.createElement("button");
          nameButton.type = "button";
          nameButton.classList.add("btn-link");
          nameButton.textContent = product.name;
          nameButton.addEventListener("click", () => this.showDetails(product));
          cell.appendChild(nameButton);
        } else {
          cell.textContent = String(value);
        }

        row.appendChild(cell);
      });

      const actionsCell = document.createElement("td");

      const editButton = document.createElement("button");
      editButton.type = "button";
      editButton.textContent = "Edit";
      editButton.classList.add("btn");
      editButton.addEventListener("click", () => this.editProduct(product));

      const deleteButton = document.createElement("button");
      deleteButton.type = "button";
      deleteButton.textContent = "Delete";
      deleteButton.style.marginLeft = "8px";
      deleteButton.classList.add("btn");
      deleteButton.classList.add("btn-danger");
      deleteButton.addEventListener("click", () => this.deleteProduct(product));

      actionsCell.append(editButton, deleteButton);
      row.appendChild(actionsCell);
      tbody.appendChild(row);
    });

    if (this.products.length === 0) {
      const row = document.createElement("tr");
      const cell = document.createElement("td");
      cell.colSpan = columns.length + 1;
      cell.textContent = "No products found.";
      row.appendChild(cell);
      tbody.appendChild(row);
    }

    table.appendChild(tbody);
    this.container.replaceChildren(table);
  }
}

export default ProductsController;