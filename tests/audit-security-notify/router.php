<?php
// Stands in for Slack: appends each request body as a line, or answers with an error.
if ( '/error' === $_SERVER['REQUEST_URI'] ) {
	http_response_code( 403 );
	return;
}
if ( '/redirect' === $_SERVER['REQUEST_URI'] ) {
	header( 'Location: /', true, 302 );
	return;
}
if ( 'POST' === $_SERVER['REQUEST_METHOD'] ) {
	file_put_contents( getenv( 'BODY_FILE' ), json_encode( json_decode( file_get_contents( 'php://input' ) ) ) . "\n", FILE_APPEND );
}
echo 'ok';
