<?php
// Test server: 503 for the first requests, then the converter.
// /always503 never recovers, and /html returns an error page with 200.
$count = getenv( 'COUNT_FILE' );
$n     = (int) @file_get_contents( $count ) + 1;
file_put_contents( $count, $n );
$path = $_SERVER['REQUEST_URI'];
if ( '/html' === $path ) {
	echo '<html>Maintenance</html>';
} elseif ( '/always503' === $path || $n < 3 ) {
	http_response_code( 503 );
	echo '<html>503 Backend.max_conn reached</html>';
} else {
	echo '<?php file_put_contents( "readme.txt", "=== Sample ===\n" );';
}
