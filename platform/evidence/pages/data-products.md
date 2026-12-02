---
title: Data products
---

In a data mesh every domain publishes its data as **data products**: ready-to-use data with an
owner, a stable way to reach it and promised quality. Each product has its own folder in the
repository with two files:

- a **data contract** (`datacontract.odcs.yaml`, Open Data Contract Standard) – the columns, their
  meaning and the quality rules the platform tests before it uses the data,
- a **product description** (`dataproduct.yaml`, Open Data Product Specification) – what the
  product is for, how to reach it, how often it changes and who may use it.

_Nothing on this page is typed by hand: the platform builds the list from those files every time
the integration job runs. A new product folder appears here automatically._

```sql totals
select count(*)                                              as products,
       count(distinct domain)                                as domains,
       sum(quality_rules)                                    as quality_rules,
       count(*) filter (where alignment = 'consumer-aligned') as consumer_products,
       count(*) filter (where contract_status = 'passed')    as passed_products
from mesh.data_products
```

<BigValue data={totals} value=products          title="Data products"/>
<BigValue data={totals} value=domains           title="Domains"/>
<BigValue data={totals} value=quality_rules     title="Tested quality rules" fmt=num0/>
<BigValue data={totals} value=consumer_products title="Built from other products"/>
<BigValue data={totals} value=passed_products   title="Passed their contract (last run)"/>

## Products per domain

**Source-aligned** products come straight from a domain's own system; **consumer-aligned** products
are built by combining other products (here: Book Analytics).

```sql per_domain
select domain, alignment, count(*) as products
from mesh.data_products
group by all
order by domain
```

<BarChart data={per_domain} x=domain y=products series=alignment swapXY=true title="Data products per domain"/>

## What each product is

```sql products
select name, domain, type, version, quality_rules, contract_status,
       case update_frequency
            when 'never' then 'snapshot'
            when 'on each run of the integration job' then 'each integration'
            when 'on each run of the sales_dw_etl job' then 'each ETL run'
            when 'on replacement of the file' then 'new file'
            else update_frequency end                as refreshed,
       replace(owner, '@bookstore.example', '')    as owner, description
from mesh.data_products
order by domain, name
```

<DataTable data={products} rows=all>
    <Column id=name title="Product"/>
    <Column id=owner title="Owner"/>
    <Column id=type/>
    <Column id=description wrap=true/>
</DataTable>

<DataTable data={products} rows=all>
    <Column id=name title="Product"/>
    <Column id=version/>
    <Column id=refreshed title="Refreshed"/>
    <Column id=quality_rules title="Rules" fmt=num0/>
    <Column id=contract_status title="Last test"/>
</DataTable>

## Quality gate – last run

Before the platform uses a product, it tests the product against its contract. The gate works
**per product**: a product that fails is not refreshed – consumers keep its **last good copy** –
while all other products are refreshed as usual.

```sql gate
select name, contract_status, data_from, coalesce(contract_reason, '') as reason
from mesh.data_products
order by contract_status = 'passed', name
```

<DataTable data={gate} rows=all>
    <Column id=name title="Product"/>
    <Column id=contract_status title="Last test"/>
    <Column id=data_from title="Data shown"/>
    <Column id=reason title="Why it failed" wrap=true/>
</DataTable>

## How to reach them

```sql access
select name, ports, access
from mesh.data_products
order by domain, name
```

<DataTable data={access} rows=all>
    <Column id=name title="Product"/>
    <Column id=ports title="Interfaces"/>
    <Column id=access title="Access" wrap=true/>
</DataTable>

Each product lives in its own folder under `domains/`, e.g. `sales/products/books/` – the contract and
the description are plain text files, reviewed and versioned in git like code.

## Personal data

A platform rule (federated governance): a column with personal data (classified *restricted* in the
contract) may only be published in a product with **limited visibility** – shared with chosen
consumers, not with the whole company. Products that do not follow the rule stop the integration.

```sql visibility
select name, domain, visibility, restricted_columns
from mesh.data_products
order by restricted_columns desc, domain, name
```

<DataTable data={visibility} rows=all>
    <Column id=name title="Product"/>
    <Column id=domain/>
    <Column id=visibility title="Who may use it"/>
    <Column id=restricted_columns title="Columns with personal data" fmt=num0/>
</DataTable>
