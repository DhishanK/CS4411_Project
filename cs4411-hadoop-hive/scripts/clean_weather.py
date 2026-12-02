from pathlib import Path
import pandas as pd

PROJECT_DIR = Path(__file__).resolve().parent.parent

RAW_DIR = PROJECT_DIR / "data" / "raw" / "weather"
OUTPUT_DIR = PROJECT_DIR / "data" / "cleaned" / "weather"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)


weather_data = []

for year in range(2019, 2025):

    print(f"Processing weather data for {year}")
    file_path = RAW_DIR / f"en_climate_daily_ON_6158355_{year}_P1D.csv"
    df = pd.read_csv(file_path)
    # keeping columns relevant to bike ridership
    df = df[
        [
            "Date/Time",
            "Max Temp (°C)",
            "Min Temp (°C)",
            "Mean Temp (°C)",
            "Total Rain (mm)",
            "Total Snow (cm)",
            "Total Precip (mm)",
            "Snow on Grnd (cm)",
            "Spd of Max Gust (km/h)"
        ]
    ].copy()

    # renaming columns
    df.columns = [
        "date",
        "max_temp",
        "min_temp",
        "mean_temp",
        "total_rain",
        "total_snow",
        "total_precip",
        "snow_on_ground",
        "max_wind_gust"
    ]

    df["date"] = pd.to_datetime(df["date"]).dt.strftime("%Y-%m-%d")

    for column in df.columns:
        if column != "date":
            df[column] = pd.to_numeric(df[column], errors="coerce")

    weather_data.append(df)


combined_weather = pd.concat(weather_data, ignore_index=True)

combined_weather = combined_weather.sort_values("date")

combined_weather = combined_weather.drop_duplicates(subset=["date"])

output_file = OUTPUT_DIR / "weather_2019_2024.csv"

combined_weather.to_csv(output_file, index=False)

print(f"Total rows: {len(combined_weather)}")
print(f"Cleaned weather data saved to {output_file}")