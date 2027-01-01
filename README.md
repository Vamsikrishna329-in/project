# Mutual Fund Analytics
## Project Overview
- This project was developed as part of the Bluestock Fintech Internship Program. The objective was to build a complete Mutual Fund Analytics platform using Python, SQLite, SQL, and Power BI/Tableau.

- The project covers the complete analytics lifecycle including data ingestion, data cleaning, exploratory data analysis (EDA), database design, dashboard development, investor analytics, and advanced risk analysis.
## Project Objectives
- Build ETL pipelines for mutual fund datasets
- Clean and transform raw data
- Store processed data in SQLite database
- Perform exploratory data analysis
- Analyze mutual fund performance metrics
- Develop interactive Power BI dashboards
- Perform advanced risk analytics
- Generate investor insights and recommendations
## Technology Stack
### Programming & Analytics
- Python
- Pandas
- NumPy
- Matplotlib
- Seaborn
- SQLite
- Power BI
- Git & GitHub
- Jupyter Notebook / Google Colab
### Database
- SQLite
- SQL
### Visualization
- Power BI Desktop
### Version Control
- Git
- GitHub
## bluestock_mf_capstone/
- **data**
  - raw
  - processed
  - db
- **notebooks**
  - 01_data_ingestion.ipynb
  - 02_data_cleaning.ipynb
  - 03_eda_analysis.ipynb
  - 04_performance_analytics.ipynb
  - 05_advanced_analytics.ipynb
- **scripts**
  - etl_pipeline.py
  - live_nav_fetch.py
  - compute_metrics.py
  - recommender.py
- **sql**
  - schema.sql
  - queries.sql
- **dashboard**
  - bluestock_mf.pbix
- **reports**
  - Final_Report.pdf
  - Presentation.pptx
- README.md
## Day-wise Work Summary
- **Day 1 – Data Ingestion & ETL**
    - Imported mutual fund datasets
    - Created ingestion notebooks
    - Built ETL workflow
- **Day 2 – Data Cleaning & Database Design**
    - Handled missing values
    - Standardized columns
    - Loaded cleaned data into SQLite
- **Day 3 – Exploratory Data Analysis**
    - Fund category analysis
    - NAV trend analysis
    - Investor distribution analysis
- **Day 4 – Fund Performance Analytics**
    - Sharpe Ratio analysis
    - Alpha and Beta analysis
    - Benchmark comparison
    - CAGR evaluation
- **Day 5 – Dashboard Development**
    - Created Power BI dashboard with:
        - Industry Overview
        - Fund Performance
        - Investor Analytics
        - SIP & Market Trends
        - Risk & NAV Detail
- **Day 6 – Advanced Analytics**
    - Implemented:
        - Historical VaR (95%)
        - Conditional VaR (CVaR)
        - Rolling 90-Day Sharpe Ratio
        - Investor Cohort Analysis
        - SIP Continuity Analysis
- **Day 7 – Documentation & Final Submission**
    - Final report preparation
    - Presentation creation
    - GitHub documentation
    - Repository cleanup
## Dashboard Screenshots
- page 1 Industry Overview
<img width="644" height="364" alt="image" src="https://github.com/user-attachments/assets/f778ddc5-7b08-486b-b506-fe07aa017db3" />

- page 2 Fund Performance
<img width="646" height="366" alt="image" src="https://github.com/user-attachments/assets/44e11337-2b10-4f24-b8ce-7b77cf25908b" />


- page 3 Investor Analytics
<img width="647" height="368" alt="image" src="https://github.com/user-attachments/assets/2cdb1c1a-4ae6-4797-b358-4b6ea9df94a7" />

- page 4 SIP & Market Trends
 <img width="647" height="368" alt="image" src="https://github.com/user-attachments/assets/f0165391-c2fd-4a71-bd35-5e61c43ce8bf" />

- page 5 Risk & NAV Detail
 <img width="646" height="364" alt="image" src="https://github.com/user-attachments/assets/2d3555aa-a2ad-41cb-b0b0-168e04babcc9" />


## Advanced Analytics
- Riskiest Equity vs. Safest Debt Schemes
<img width="1842" height="997" alt="image" src="https://github.com/user-attachments/assets/21f85e07-df02-4dcc-a7b1-e863a6e4c46f" />

- 5 flagship equity schemes
<img width="2017" height="1215" alt="image" src="https://github.com/user-attachments/assets/d2fe82e3-98f1-4784-a4c5-79522c188b54" />

- Fund Recommendations
<img width="2226" height="987" alt="image" src="https://github.com/user-attachments/assets/13a92d9b-36a8-4560-a959-3804d20aa041" />


- 5 Most Consistent vs. 5 Highest-Gap At-Risk

<img width="1701" height="698" alt="image" src="https://github.com/user-attachments/assets/23916f96-5da0-425b-ac56-bc0600aa8e70" />
- HHI Summary across 34 Equity Funds
<img width="1887" height="1417" alt="image" src="https://github.com/user-attachments/assets/71ec88f6-0ce9-49e1-90cf-4e1cc39bb601" />

## Key Deliverabilities
### Dashboard

- dashboard/bluestock_mf_dashboard.pbix

- dashboard/Dashboard.pdf

- Notebooks

    - 01_data_ingestion.ipynb

    - 02_data_cleaning.ipynb

    - 03_eda_analysis.ipynb

    - 04_performance_analytics.ipynb

    - 05_advanced_analytics.ipynb

- Reports

    - var_cvar_report.csv

    - rolling_sharpe_chart.png

    - fund_scorecard.csv

    - benchmark_comparison.png

- Risk Metrics
    - Value at Risk (VaR)
    - Conditional Value at Risk (CVaR)
    - Rolling Sharpe Ratio
- Fund Analytics
    - Alpha Analysis
    - Beta Analysis
    - Risk Adjusted Return Analysis
    - Benchmark Comparison
- Investor Analytics
    - Investor Cohort Analysis
    - SIP Continuity Analysis
    - State-wise Investments
    - Age Group Analysis
- Portfolio Analytics
    - Sector Allocation
    - Concentration Analysis (HHI)
    - Category Performance Comparison
### Dashboard Pages
 Page 1 — Industry Overview: Navy header + 4 KPI cards (₹62.74L Cr, ₹31,002 Cr, 26.12 Cr, 1,522), AUM Trend Area chart, AUM by AMC Bar chart (Top 3 in Orange), and Investor Folio Stacked Area chart.

Page 2 — Fund Performance: 2 dropdown slicers (category, fund_house), 3-Year Return Bar chart, Risk vs. Return Scatter chart, and the Scheme Performance Scorecard table.

Page 3 — Investor Analytics: 2 KPI cards (₹352.16 Cr, 32,778), Transaction Mix Donut chart, Age Group & City Tier Column chart, Top 10 States Bar chart, and Payment Mode Bar chart.

Page 4 — SIP & Market Trends: Monthly SIP Inflows Column chart, Benchmark Index Line chart, and the Category Net Inflows Matrix heatmap.

Page 5 — Risk & NAV Detail: Single-scheme dropdown slicer (scheme_name), Daily NAV History Line chart, CVaR 95% Risk Bar chart, and the Risk Scorecard table.

## Author

Lagisetty Vamsi Krishna

B.Tech Student

Data Analyst Intern

Bluestock Fintech Internship
