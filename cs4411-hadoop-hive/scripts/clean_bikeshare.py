from pathlib import Path
import pandas as pd


PROJECT_DIR = Path(__file__).resolve().parent.parent

RAW_DIR = PROJECT_DIR / "data" / "raw" / "bikeshare"
OUTPUT_DIR = PROJECT_DIR / "data" / "cleaned" / "bikeshare"

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

for year in range(2019, 2025):

    print(f"\nProcessing year {year}")

    folder = RAW_DIR / f"bikeshare-ridership-{year}"
    single_file = RAW_DIR / f"bikeshare-ridership-{year}.csv"

    if folder.is_dir():
        files = sorted(folder.rglob("*.csv"))
    elif single_file.is_file():
        files = [single_file]
    else:
        raise FileNotFoundError(f"Data not found for {year}")
    if not files:
        raise FileNotFoundError(f"No CSV files found for {year}")

    print(f"Number of CSV files: {len(files)}")

    output_file = OUTPUT_DIR / f"trips_{year}.csv"

    original_count = 0
    cleaned_count = 0
    first_chunk = True

    with open(output_file, "w", encoding="utf-8", newline="") as output:
        for file in files:

            print(f"Reading {file.name}")

            for df in pd.read_csv(
                file,
                chunksize=100000,
                dtype="string",
                encoding="utf-8-sig",
                encoding_errors="replace"
            ):

                original_count += len(df)

                df.columns = (df.columns.str.strip().str.lower().str.replace(r"\s+", "_", regex=True)
                )

                df = df[[
                    "trip_id",
                    "trip_duration",
                    "start_station_id",
                    "end_station_id",
                    "start_time"
                ]].copy()


                df["trip_id"] = pd.to_numeric(df["trip_id"], errors="coerce")

                df["trip_duration"] = pd.to_numeric(df["trip_duration"], errors="coerce")

                df["start_time"] = pd.to_datetime(
                    df["start_time"],
                    format="mixed",
                    errors="coerce"
                )

                df["start_station_id"] = df["start_station_id"].str.strip()
                df["end_station_id"] = df["end_station_id"].str.strip()

                df = df.replace("", pd.NA)

                df = df.dropna()

                df = df[df["trip_id"] > 0]
                df = df[df["trip_duration"] > 0]

                df = df[df["trip_id"] % 1 == 0]
                df = df[df["trip_duration"] % 1 == 0]

                df["trip_id"] = df["trip_id"].astype("int64")
                df["trip_duration"] = df["trip_duration"].astype("int64")

                df = df[df["start_time"].dt.year == year].copy()

                df["trip_date"] = df["start_time"].dt.strftime("%Y-%m-%d")

                df["trip_year"] = df["start_time"].dt.year

                df["trip_month"] = df["start_time"].dt.month

                df = df.rename(columns={
                    "trip_duration": "duration_seconds"
                })

                df = df[[
                    "trip_id",
                    "trip_date",
                    "trip_year",
                    "trip_month",
                    "start_station_id",
                    "end_station_id",
                    "duration_seconds"
                ]]
                df.to_csv(output, index=False, header=first_chunk)
                first_chunk = False # preventing column headers for other chunks
                cleaned_count += len(df)

    print(f"Original records: {original_count:,}")
    print(f"Cleaned records: {cleaned_count:,}")
    print(f"Removed records: {original_count - cleaned_count:,}")
    print(f"Saved to: {output_file.name}")


print("\nAll Bike Share datasets have been cleaned.")