-- All data products of the mesh: the platform builds this list from the
-- contracts and product descriptions of every domain (integration job).
SELECT * REPLACE (replace(access, chr(10), ' · ') AS access)
FROM mesh.data_products
