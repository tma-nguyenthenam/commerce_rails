import BaseComponent from 'components/base_component';

export class DashboardComponent extends BaseComponent {
  init() {
    this.orderTableBody = document.getElementById("ordersBody");
    this.getDashboardStats();
    this.getRevenueBarChart();
    this.getSalesByCategoryChart();
    this.getRecentOrdersTable();
  }

  getDashboardStats() {
    const url = document.getElementById('api_v1_dashboard_stats_path')?.value;
    fetch(url)
      .then(r => r.json())
      .then(({ stats }) => {
        stats.forEach(s => {
          const arrow = s.direction === 'up' ? '▲' : '▼';
          document.querySelector(`[data-stat="${s.label}"] .value`).textContent = s.value;
          document.querySelector(`[data-stat="${s.label}"] .trend`)
            .className = `trend ${s.direction}`;
          document.querySelector(`[data-stat="${s.label}"] .trend`).textContent =
            `${arrow} ${s.change}%`;
        });
      })
  }

  getRevenueBarChart() {
    const loader = document.createElement("div");
    loader.classList.add("loader");
    loader.classList.add("loader_bubble");
    loader.style.cssText = "margin: auto";
    const chart = document.getElementById("chart");
    chart.appendChild(loader);
    const url = document.getElementById('api_v1_dashboard_revenue_by_month_path')?.value;
    fetch(url)
      .then(r => r.json())
      .then(({ months }) => {
        this.renderRevenueBarChart(months);
      })
  }

  renderRevenueBarChart(months) {
    /* ----- Revenue bar chart ----- */
    const chart = document.getElementById("chart");
    chart.innerHTML = '';
    months.forEach(([m, v]) => {
      const col = document.createElement("div");
      col.className = "bar-col";
      col.innerHTML = '<div class="bar" data-val="$' + (v * 0.6).toFixed(1) + 'k" style="height:0"></div><span class="m">' + m + '</span>';
      chart.appendChild(col);
    });
    const maxRevenue = Math.max(...months.map(([, revenue]) => revenue));
    requestAnimationFrame(() => {
      requestAnimationFrame(() => {
        document.querySelectorAll(".bar").forEach((b, i) => {
          b.style.height = (months[i][1] / maxRevenue) * 100 + "%";
        });
      });
    });
  }

  getSalesByCategoryChart() {
    const loader = document.createElement("div");
    loader.classList.add("loader");
    loader.classList.add("loader_bubble");
    loader.style.cssText = "margin: auto";
    const wrap = document.querySelector(".donut-wrap");
    const legend = wrap?.querySelector(".legend");
    legend.appendChild(loader);
    const url = document.getElementById('api_v1_dashboard_category_order_percentages_path')?.value;
    fetch(url)
      .then(r => r.json())
      .then((data) => {
        this.renderSalesByCategoryChart(data);
      })
  }

  renderSalesByCategoryChart(data) {
    const wrap = document.querySelector(".donut-wrap");
    const donut = wrap?.querySelector(".donut");
    const centerCount = wrap?.querySelector(".center b");
    const legend = wrap?.querySelector(".legend");
  
    if (!donut || !centerCount || !legend) return;
  
    const categories = Array.isArray(data.categories) ? data.categories : [];
    const palette = ["#6366f1", "#10b981", "#f59e0b", "#ef4444", "#06b6d4", "#8b5cf6"];
  
    centerCount.textContent = Number(data.total_orders || 0).toLocaleString();
  
    // Normalize the slices so the donut always totals 100%.
    const total = categories.reduce(
      (sum, item) => sum + Math.max(0, Number(item.orders) || 0),
      0
    );
  
    let angle = 0;
    const stops = [];
  
    categories.forEach((item, index) => {
      const count = Math.max(0, Number(item.orders) || 0);
      const share = total > 0 ? (count / total) * 100 : 0;
      const color = palette[index % palette.length];
  
      if (share > 0) {
        stops.push(`${color} ${angle}% ${angle + share}%`);
        angle += share;
      }
  
      item._chartShare = share;
      item._chartColor = color;
    });
  
    donut.style.background = stops.length
      ? `conic-gradient(${stops.join(", ")})`
      : "#e5e7eb";
  
    // Rebuild the legend without inserting category names as HTML.
    legend.replaceChildren();
  
    categories.forEach((item) => {
      const row = document.createElement("div");
      row.className = "row";
  
      const swatch = document.createElement("span");
      swatch.className = "sw";
      swatch.style.backgroundColor = item._chartColor;
  
      const label = document.createElement("span");
      label.textContent = item.category;
  
      const value = document.createElement("span");
      value.className = "val";
      value.textContent = `${item._chartShare.toFixed(0)}%`;
  
      row.append(swatch, label, value);
      legend.appendChild(row);
    });
  }

  getRecentOrdersTable() {
    this.orderTableBody.innerText = "Loading...";
    const url = document.getElementById('api_v1_dashboard_orders_path')?.value;
    fetch(url)
      .then(r => r.json())
      .then(({ rows }) => {
        this.renderOrders(rows);
      })
  }

  renderOrders(orders) {
    this.orderTableBody.innerHTML = orders.map(o => {
      return '<tr>' +
        '<td style="font-weight:600">#' + o.order_id + '</td>' +
        '<td>' + o.customer_name + '</td>' +
        '<td>' + o.product_name + '</td>' +
        '<td style="color:var(--muted)">' + o.created_at + '</td>' +
        '<td style="font-weight:600">' + o.order_total + '</td>' +
        '<td><span class="pill ' + o.order_status + '">' + o.order_status.charAt(0).toUpperCase() + o.order_status.slice(1) + '</span></td>' +
        '</tr>';
    }).join("");
  }
}
