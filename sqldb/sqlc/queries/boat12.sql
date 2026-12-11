-- name: InsertBoat12Invoice :exec
INSERT INTO boat12_invoices (
    invoice_id, offer_id, envelope
) VALUES (
    $1, $2, $3
);

-- name: FetchBoat12Invoice :one
SELECT offer_id, envelope
FROM boat12_invoices
WHERE invoice_id = $1;
