use myperl;


class myperl::GSheets
{
	has key_file		=>	( ro, isa => Str, required );
	has spreadsheet_id	=>	( ro, isa => Str, required );
	has scope			=>	( ro, isa => Str, default => 'https://www.googleapis.com/auth/spreadsheets' );

	has ua				=>	( ro, lazy, builder => '_build_ua' );
	has creds			=>	( ro, isa => HashRef, lazy, builder => '_build_creds' );
	# Tokens last an hour, and these scripts run for seconds.
	has access_token	=>	( ro, isa => Str, lazy, builder => '_build_access_token' );


	method _build_ua
	{
		use LWP::UserAgent ();
		return LWP::UserAgent->new( timeout => 60 );
	}


	method _build_creds
	{
		use JSON::PP ();

		open my $fh, '<', $self->key_file or die("can't read service account key " . $self->key_file . ": $!");
		my $json = do { local $/; <$fh> };
		close $fh;
		return JSON::PP::decode_json($json);
	}


	# RS256 signing is shelled out to openssl(1) to avoid a CPAN crypto dependency.
	method _build_access_token
	{
		use JSON::PP ();
		use MIME::Base64 qw< encode_base64url >;

		my $creds = $self->creds;
		my $now   = time;
		my $input = join '.', map { encode_base64url(JSON::PP::encode_json($_)) }
				{ alg => 'RS256', typ => 'JWT' },
				{
					iss		=>	$creds->{client_email},
					scope	=>	$self->scope,
					aud		=>	$creds->{token_uri},
					iat		=>	$now,
					exp		=>	$now + 3600,
				};

		my $res = $self->ua->post( $creds->{token_uri},
				{
					grant_type	=>	'urn:ietf:params:oauth:grant-type:jwt-bearer',
					assertion	=>	"$input." . encode_base64url( $self->_sign($input) ),
				});
		die("Google rejected our service account: " . $res->status_line . "\n" . $res->decoded_content)
				unless $res->is_success;

		return JSON::PP::decode_json( $res->decoded_content )->{access_token};
	}


	method _sign ($input)
	{
		use File::Temp ();
		use IPC::Open2 ();

		# openssl will only read the key from a file.
		my $pem = File::Temp->new( SUFFIX => '.pem' );
		chmod 0600, $pem->filename;
		print $pem $self->creds->{private_key};
		$pem->flush;

		my ($out, $in);
		my $pid = IPC::Open2::open2($out, $in, qw< openssl dgst -sha256 -sign >, $pem->filename);
		binmode $_ foreach $in, $out;
		print $in $input;
		close $in;
		my $signature = do { local $/; <$out> };
		close $out;
		waitpid $pid, 0;
		die("openssl could not sign our JWT") if $? or not length $signature;

		return $signature;
	}


	method _url ($suffix, %params)
	{
		use URI ();

		my $uri = URI->new('https://sheets.googleapis.com/v4/spreadsheets/' . $self->spreadsheet_id . $suffix);
		$uri->query_form(%params) if %params;
		return $uri->as_string;
	}

	method _values_path ($range)
	{
		use URI::Escape ();
		return '/values/' . URI::Escape::uri_escape($range);
	}


	method _api ($verb, $url, $body?)
	{
		use HTTP::Request ();
		use JSON::PP ();

		my $req = HTTP::Request->new( $verb => $url );
		$req->header( Authorization => 'Bearer ' . $self->access_token );
		if (defined $body)
		{
			$req->header( 'Content-Type' => 'application/json' );
			$req->content( JSON::PP::encode_json($body) );
		}

		my $res = $self->ua->request($req);
		die("Sheets API $verb failed: " . $res->status_line . "\n" . $res->decoded_content) unless $res->is_success;

		return JSON::PP::decode_json( $res->decoded_content );
	}


	method sheet_props
	{
		my $data = $self->_api( GET => $self->_url( '', fields => 'sheets.properties(sheetId,title,gridProperties)' ) );

		my %props;
		foreach my $sheet (@{ $data->{sheets} })
		{
			my $prop = $sheet->{properties};
			$props{ $prop->{title} } =
			{
				id			=>	$prop->{sheetId},
				rows		=>	$prop->{gridProperties}{rowCount},
				columns		=>	$prop->{gridProperties}{columnCount},
				# the API omits this key entirely when nothing is frozen
				frozen_rows	=>	$prop->{gridProperties}{frozenRowCount} // 0,
			};
		}

		return \%props;
	}


	method get_values ($range, %params)
	{
		my $data = $self->_api( GET => $self->_url( $self->_values_path($range), %params ) );
		return $data->{values} // [];
	}

	method set_values ($range, $rows, $how = 'RAW')
	{
		return $self->_api( PUT => $self->_url( $self->_values_path($range), valueInputOption => $how ),
				{ values => $rows } );
	}

	method clear_values ($range)
	{
		return $self->_api( POST => $self->_url( $self->_values_path($range) . ':clear' ), {} );
	}

	method batch_update ($requests)
	{
		return $self->_api( POST => $self->_url(':batchUpdate'), { requests => $requests } );
	}
}


1;
