import argparse
from pathlib import Path

import matplotlib

matplotlib.use("Agg")

from matplotlib import pyplot as plt


def benchmark_rows(results):
    rows = [
        [cell.strip() for cell in line.strip("|").split("|")]
        for line in results.read_text(encoding="utf-8").splitlines()
        if line.startswith("|")
    ]
    columns, _, *samples = rows
    return [dict(zip(columns, sample)) for sample in samples]


def plot(results, output):
    driver_labels = {
        "mini_capybara_driver": "Mini Capybara Driver",
        "selenium": "Selenium",
        "playwright": "Playwright",
        "cuprite": "Cuprite",
    }
    rows = benchmark_rows(results)
    drivers = [driver_labels[row["Driver"]] for row in rows]
    colors = ["#2563eb" if row["Driver"] == "mini_capybara_driver" else "#8b99ad" for row in rows]
    metrics = (
        ("Wall time", "Wall time (s)", "s", 2),
        ("CPU time", "CPU time (s)", "s", 2),
        ("Peak memory", "Peak tree RSS (MiB)", "MiB", 1),
    )

    figure, panels = plt.subplots(1, 3, figsize=(11.5, 2.85), sharey=True)
    figure.subplots_adjust(left=0.175, right=0.985, top=0.82, bottom=0.14, wspace=0.3)
    figure.suptitle("Capybara browser benchmark", x=0.175, y=0.99, ha="left",
                    fontsize=15, fontweight="bold", color="#19283e")
    for panel, (title, column, unit, precision) in zip(panels, metrics):
        values = [float(row[column]) for row in rows]
        bars = panel.barh(drivers, values, color=colors, height=0.52)
        panel.set_title(title, loc="left", fontsize=11, fontweight="bold", color="#19283e")
        panel.set_xlim(0, max(values) * 1.43)
        panel.bar_label(
            bars,
            labels=[f"{value:,.{precision}f} {unit}" for value in values],
            padding=4,
            fontsize=9,
            color="#19283e",
        )
        panel.set_axisbelow(True)
        panel.grid(axis="x", color="#e2e8f0")
        panel.tick_params(axis="both", length=0, colors="#34445c", labelsize=9)
        for spine in panel.spines.values():
            spine.set_visible(False)
    panels[0].invert_yaxis()
    figure.savefig(output, dpi=180, facecolor="white")
    plt.close(figure)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("results", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    plot(args.results, args.output)
