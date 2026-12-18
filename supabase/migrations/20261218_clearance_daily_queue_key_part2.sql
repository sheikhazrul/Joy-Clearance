-- Part 2: run only when the daily tent QR goes live. Stops the old link (printed QR, joyclearance.netlify.app/q with no key).
-- register_clearance_queue_key still works: it runs as the function owner.
revoke execute on function public.register_clearance_queue(text, text, text, text, text, boolean) from public, anon, authenticated;
